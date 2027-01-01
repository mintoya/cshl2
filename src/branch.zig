//! Closed compile-time expressions. Lowering records operations and jump
//! targets. Only execution reads mutable storage or performs an operation.
const std = @import("std");
const lower = @import("lower.zig");
const ops = @import("ops.zig");
const types = @import("types.zig");
const Ast = @import("ast.zig").Ast;
const SrcRef = @import("ast.zig").SrcRef;
const State = lower.State;
const Val = lower.Val;
const B = types.BuiltinTypes;
const Type = types.Type;
const Error = lower.Error || error{Dynamic};

const Instruction = struct {
    at: SrcRef.Optional,
    op: union(enum) {
        value: Val,
        arg: usize,
        local: usize,
        save: usize,
        place,
        where,
        at,
        binary: B,
        builtin: struct { op: B, count: usize },
        construct: Type,
        typeof,
        type_query: usize,
        loop,
        repeat: usize,
        endloop,
        member: struct { callee: Val, node: Ast },
        invoke: struct { target: *lower.Function, indirect: ?usize, node: Ast },
        argument: usize,
        assign,
        fail,
        drop,
        nothing,
        unless: usize,
        jump: usize,
    },
};

// Dependent signatures run in the same evaluator as the body. Their
// argument indices refer only to parameters already converted by stCall.
const SignatureType = union(enum) {
    fixed: Type,
    expression: struct { code: []const Instruction, site: SrcRef },

    pub fn start(plan: SignatureType, s: *State, st: *lower.CallSt) lower.Error!void {
        const expr = plan.expression;
        try s.push(.{ .tag = .compiled, .node = .{ .id = expr.site }, .scope = st.func.scope, .cx = null, .base = 0, .p = .{ .compiled = .{ .code = expr.code, .slots = 0, .args = st.pvals.items } } });
    }
};

pub const Program = struct {
    code: []const Instruction,
    slots: usize,
    params: []const SignatureType,
    names: []const SrcRef,
    result: SignatureType,
    site: SrcRef,
    conversion: ?Val,
    callbacks: []const usize,

    pub fn accepts(p: Program, s: *State, args: []const Val) bool {
        for (p.callbacks) |k| {
            const v = args[k];
            if (v.loc != .mem or !s.plainIs(v.T, .Fn)) return false;
            if (s.functions.items[State.rd(u32, v).*].is_macro) return false;
        }
        return true;
    }

    pub fn start(p: Program, s: *State, st: *lower.CallSt) lower.Error!void {
        const i = s.frames.items.len;
        try s.push(.{ .tag = .compiled, .node = .{ .id = p.site }, .scope = st.func.scope, .cx = null, .base = 0, .p = .{ .compiled = .{ .code = p.code, .slots = p.slots, .args = st.pvals.items } } });
        return step(s, i);
    }
};

pub const Frame = struct {
    code: []const Instruction,
    args: []const Val = &.{},
    slots: usize,
    pc: usize = 0,
    local_base: usize = 0,
    temporary: bool = false,
    type_query: bool = false,
    loop_base: usize = 0,
};

// A dependent parameter can request the argument as syntax. Keep that
// data independent of the function's mutable resolution slots.
fn copySyntax(s: *State, node: Ast) lower.Error!Ast {
    if (node != .call) return node;
    const items = try s.a.alloc(Ast, node.call.len);
    for (items, node.call) |*dst, src| dst.* = try copySyntax(s, src);
    return .{ .call = items };
}

pub fn skipArgument(s: *State, i: usize) void {
    const frame = &s.fr(i - 1).p.compiled;
    frame.pc = frame.code[frame.pc].op.argument;
}

// The call evaluator requests each argument after determining its parameter
// type. Run just that range of the caller's code, sharing its local slots.
pub fn pushArgument(s: *State, i: usize, node: Ast) lower.Error!void {
    const parent = s.fr(i - 1);
    const frame = &parent.p.compiled;
    const start = frame.pc;
    const end = frame.code[start].op.argument;
    return pushRange(s, parent, node, start + 1, end, false);
}

fn pushRange(s: *State, parent: *lower.Frame, node: Ast, start: usize, end: usize, type_query: bool) lower.Error!void {
    const frame = &parent.p.compiled;
    frame.pc = end;
    try s.push(.{
        .tag = .compiled,
        .node = node,
        .scope = parent.scope,
        .cx = null,
        .base = 0,
        .p = .{ .compiled = .{
            .code = frame.code[0..end],
            .pc = start,
            .type_query = type_query,
            .args = frame.args,
            .slots = 0,
            .local_base = frame.local_base,
        } },
    });
}

pub fn step(s: *State, i: usize) lower.Error!void {
    const f = s.fr(i);
    const frame = &f.p.compiled;
    const code = frame.code;
    var pc = frame.pc;
    if (pc == 0) {
        frame.local_base = f.base;
        if (frame.slots != 0) try s.vals.resize(s.a, f.base + frame.slots);
    }
    while (pc < code.len) {
        const ins = code[pc];
        pc += 1;
        const at = ins.at.get();
        const v = switch (ins.op) {
            .value => |x| x,
            .arg => |k| frame.args[k],
            .local => |k| s.vals.items[frame.local_base + k],
            .save => |k| {
                s.vals.items[frame.local_base + k] = s.vals.items[s.vals.items.len - 1];
                continue;
            },
            .place => try ops.placeOf(s, null, s.pop(), at),
            .where => try ops.where(s, null, s.pop(), at),
            .at => try ops.atPtr(s, null, s.pop(), at),
            .argument => unreachable,
            .member => |call| {
                frame.pc = pc;
                const receiver = s.pop();
                // The synthesized receiver belongs to this expansion only.
                const scope = try s.child(f.scope, .block);
                try s.pushEval(call.node, scope, null);
                return s.callReceiver(i + 1, call.callee, receiver);
            },
            .invoke => |call| {
                frame.pc = pc;
                const target = if (call.indirect) |k| s.functions.items[State.rd(u32, frame.args[k]).*] else call.target;
                try s.pushEval(call.node, f.scope, null);
                try @import("call.zig").startSyntaxCall(s, i + 1, target, call.node.call[1..], false);
                s.fr(i + 1).p.call.lowered_args = true;
                return;
            },
            .construct => |t| try ops.construct(s, t, at),
            .typeof => try s.typeVal(s.pop().T),
            .type_query => |end| {
                const node: Ast = if (at) |r| .{ .id = r } else f.node;
                return pushRange(s, f, node, pc, end, true);
            },
            .loop => {
                // Save the enclosing loop on the value stack. The body can
                // discard all its temporaries on repeat without a scope.
                try s.vals.append(s.a, try s.of(s.mk(.ulonglong), u64, @intCast(frame.loop_base)));
                frame.loop_base = s.vals.items.len;
                continue;
            },
            .repeat => |start| {
                s.vals.items.len = frame.loop_base;
                pc = start;
                continue;
            },
            .endloop => {
                const result = s.pop();
                frame.loop_base = @intCast(State.rd(u64, s.pop()).*);
                try s.vals.append(s.a, result);
                continue;
            },
            .builtin => |call| {
                // Use the same builtin implementation as ordinary evaluation.
                const base = s.vals.items.len - call.count;
                frame.pc = pc;
                const node: Ast = if (at) |site| .{ .id = site } else f.node;
                try s.push(.{ .tag = .eval, .node = node, .scope = f.scope, .cx = null, .base = 0 });
                s.fr(i + 1).base = @intCast(base);
                return @import("builtins.zig").apply(s, i + 1, call.op, s.vals.items[base..]);
            },
            .nothing => try s.voidVal(),
            .drop => {
                _ = s.pop();
                continue;
            },
            .unless => |end| {
                if (!try s.boolOf(null, s.pop(), at)) pc = end;
                continue;
            },
            .jump => |end| {
                pc = end;
                continue;
            },
            .fail => return s.fail(at, "{s}", .{try s.strOf(null, s.pop(), at)}),
            .binary => |b| blk: {
                const rhs = s.pop();
                break :blk try ops.binop(s, null, b, s.pop(), rhs, at);
            },
            .assign => blk: {
                const rhs = s.pop();
                break :blk try ops.assign(s, null, s.pop(), rhs, at);
            },
        };
        try s.vals.append(s.a, v);
    }
    std.debug.assert(s.vals.items.len == f.base + frame.slots + 1);
    if (frame.temporary) s.a.free(code);
    const result = s.pop();
    return s.finish(i, if (frame.type_query) try s.typeVal(result.T) else result);
}

const Builder = struct {
    s: *State,
    scope: *lower.Scope,
    params: []const Ast,
    code: std.ArrayList(Instruction) = .empty,
    locals: std.ArrayList(Local) = .empty,
    block_start: usize = 0,
    in_block: bool = false,
    slots: usize = 0,
    has_bind: bool = false,
    loop_start: ?usize = null,
    pending_exit: bool = false,
    inputs: []const Val = &.{},
    callbacks: std.ArrayList(usize) = .empty,
    replay: bool = false,
    has_call: bool = false,
    branches: usize = 0,
    in_arm: bool = false,
    local_args: bool = false,
    param_types: []const Type = &.{},
    result_type: ?Type = null,

    const Local = struct {
        name: SrcRef,
        source: @FieldType(Instruction, "op"),
        ty: ?Type,
        varies: bool,
        hidden: bool = false,
        index: usize,
    };

    fn emit(b: *Builder, x: Ast, op: @FieldType(Instruction, "op")) Error!void {
        b.result_type = switch (op) {
            .arg => |k| b.param_types[k],
            .value => |v| v.T,
            .nothing => b.s.mk(.void),
            else => null,
        };
        try b.code.append(b.s.a, .{ .op = op, .at = .init(State.srcOf(x)) });
    }

    fn local(b: *Builder, x: Ast) ?*Local {
        if (x != .id) return null;
        var i = b.locals.items.len;
        while (i > 0) {
            i -= 1;
            const l = &b.locals.items[i];
            if (State.isId(x, l.name.gets())) return l;
        }
        return null;
    }

    fn param(b: *Builder, x: Ast) ?usize {
        if (x != .id) return null;
        for (b.params, 0..) |p, k| if (State.isId(x, p.call[1].id.gets())) return k;
        return null;
    }

    fn value(b: *Builder, x: Ast) Error!Val {
        if (x == .val) return x.val.value();
        if (b.local(x)) |l| {
            if (l.hidden or l.source != .value) return error.Dynamic;
            return l.source.value;
        }
        if (x != .id or b.param(x) != null) return error.Dynamic;
        const name = x.id.gets();
        if (name.len == 0 or name[0] == '@' or State.isId(x, "'") or State.isId(x, "`") or
            State.isId(x, "^") or State.isId(x, "\\") or State.isId(x, "..")) return error.Dynamic;
        const sym = try b.s.symOfRef(x.id);
        const v = (State.findAt(b.scope, sym, null) orelse null) orelse {
            if (b.in_arm and !b.replay) return b.s.fail(x.id, "`{s}` isn't bound", .{name});
            return error.Dynamic;
        };
        if (v.loc != .mem) return error.Dynamic;
        return v;
    }

    fn builtin(b: *Builder, x: Ast) Error!B {
        if (x == .id) {
            const name = x.id.gets();
            if (name.len > 1 and name[0] == '@') return State.builtinNamed(name[1..]) orelse error.Dynamic;
        }
        const v = try b.value(x);
        if (!b.s.plainIs(v.T, .builtin)) return error.Dynamic;
        return State.rd(B, v).*;
    }

    // The flag describes the inputs of an expression, including references
    // read by a comparison whose result is itself an ordinary bool.
    fn expr(b: *Builder, x: Ast, depth: usize) Error!bool {
        if (depth >= 128) return error.Dynamic;
        if (x == .nil) {
            try b.emit(x, .nothing);
            return false;
        }
        if (x != .call) {
            if (b.local(x)) |l| {
                if (l.hidden) return error.Dynamic;
                try b.emit(x, l.source);
                b.result_type = l.ty;
                return l.varies;
            }
            if (b.param(x)) |k| {
                try b.emit(x, .{ .arg = k });
                return b.param_types[k].raw != .type;
            }
            const v = try b.value(x);
            try b.emit(x, .{ .value = v });
            if (b.local_args and x == .id and v.T.raw != .type) {
                var scope: ?*lower.Scope = b.scope;
                const sym = try b.s.symOfRef(x.id);
                while (scope) |sc| : (scope = sc.parent) {
                    if (sc.ownBinding(sym) != null) {
                        if (sc.kind == .func and v.T.raw != .ast) return true;
                        break;
                    }
                }
            }
            return v.T.decorators.@"&" or b.s.levels(v.T)[0].@"volatile";
        }
        if (x.call.len == 0) return error.Dynamic;
        const args = x.call[1..];
        const head = x.call[0];
        const op = b.builtin(head) catch |err| switch (err) {
            error.Dynamic => {
                const indirect = if (b.local(head) == null) b.param(head) else null;
                const callee = if (indirect) |k| b.inputs[k] else try b.value(head);
                if (indirect == null and args.len == 0 and b.s.plainIs(callee.T, .type)) {
                    const t = try b.s.typeOf(callee, State.srcOf(head));
                    if (State.isUser(t.raw)) return error.Dynamic;
                    try b.emit(x, .{ .construct = t });
                    b.result_type = t;
                    return false;
                }
                if (callee.loc != .mem or !b.s.plainIs(callee.T, .Fn)) return error.Dynamic;
                // Overloaded member access evaluates the receiver once and
                // passes the member name through as syntax, even in an arm.
                if (args.len == 2 and indirect == null) {
                    const source = if (head == .val and State.srcOf(head) != null)
                        Ast{ .id = State.srcOf(head).? }
                    else
                        head;
                    if (State.isId(source, ".")) {
                        _ = try b.expr(args[0], depth + 1);
                        try b.emit(x, .{ .member = .{ .callee = callee, .node = try copySyntax(b.s, x) } });
                        b.has_call = true;
                        return true;
                    }
                }
                const target = b.s.functions.items[State.rd(u32, callee).*];
                // Inline syntax must expand in the caller before we close
                // its body. Ordinary callees own their entire signature.
                if (target.is_macro) return error.Dynamic;
                b.has_call = true;
                if (indirect) |k| try b.callbacks.append(b.s.a, k);
                const syntax = try copySyntax(b.s, x);
                try b.emit(x, .{ .invoke = .{ .target = target, .indirect = indirect, .node = syntax } });
                var varies = false;
                // An argument executes in its own frame. A repeat crossing
                // that boundary needs the evaluator's unwind machinery.
                const surrounding_loop = b.loop_start;
                b.loop_start = null;
                defer b.loop_start = surrounding_loop;
                for (args) |arg| {
                    const start = b.code.items.len;
                    try b.emit(arg, .{ .argument = 0 });
                    varies = try b.expr(arg, depth + 1) or varies;
                    b.code.items[start].op.argument = b.code.items.len;
                }
                b.result_type = null;
                return varies;
            },
            else => |e| return e,
        };
        switch (op) {
            .@"if" => {
                if (args.len < 2 or args.len > 3) return error.Dynamic;
                // First let invariant guards select valid syntax. During the
                // second pass we can retain both if both resolve independently.
                const varying = try b.expr(args[0], depth + 1);
                if (!varying and !b.replay) return error.Dynamic;
                b.branches += 1;
                const previous = b.in_arm;
                b.in_arm = varying;
                defer b.in_arm = previous;
                const test_pc = b.code.items.len;
                try b.emit(x, .{ .unless = 0 });
                const before = b.locals.items.len;
                _ = try b.expr(args[1], depth + 1);
                if (b.locals.items.len != before) return error.Dynamic;
                const end_pc = b.code.items.len;
                try b.emit(x, .{ .jump = 0 });
                b.code.items[test_pc].op.unless = b.code.items.len;
                if (args.len == 3) {
                    _ = try b.expr(args[2], depth + 1);
                    if (b.locals.items.len != before) return error.Dynamic;
                } else try b.emit(x, .nothing);
                b.code.items[end_pc].op.jump = b.code.items.len;
                b.result_type = null;
                return true;
            },
            .bind => {
                if (args.len != 2 or args[0] != .id or (!b.in_block and b.local_args)) return error.Dynamic;
                const name = args[0].id;
                const text = name.gets();
                if (text.len == 0 or text[0] == '@' or State.isId(args[0], "'") or State.isId(args[0], "`") or
                    State.isId(args[0], "^") or State.isId(args[0], "\\") or State.isId(args[0], "..")) return error.Dynamic;
                const start = b.code.items.len;
                const varies = try b.expr(args[1], depth + 1);
                if (!b.in_block and b.param(args[0]) != null) return error.Dynamic;
                for (b.locals.items[b.block_start..]) |l| {
                    if (!l.hidden and State.isId(args[0], l.name.gets())) return error.Dynamic;
                }
                // Aliases directly reuse their source. A computed initializer
                // runs once and leaves its result in a per-invocation slot.
                const ty = b.result_type;
                var source = b.code.items[start].op;
                if (b.code.items.len != start + 1 or (source != .value and source != .arg and source != .local)) {
                    source = .{ .local = b.slots };
                    try b.emit(x, .{ .save = b.slots });
                    b.slots += 1;
                    b.result_type = ty;
                }
                try b.locals.append(b.s.a, .{ .index = b.locals.items.len, .name = name, .source = source, .ty = ty, .varies = varies });
                b.has_bind = true;
                return varies;
            },
            .unbind => {
                if (args.len != 1 or b.in_arm) return error.Dynamic;
                const l = b.local(args[0]) orelse return error.Dynamic;
                if (l.hidden or l.index < b.block_start) return error.Dynamic;
                l.hidden = true;
                try b.emit(x, .nothing);
                return false;
            },
            .at, .where => {
                if (args.len != 1) return error.Dynamic;
                const arg = args[0];
                if (op == .at and arg == .call and arg.call.len == 2 and State.isId(arg.call[0], "@where")) {
                    _ = try b.expr(arg.call[1], depth + 1);
                    const ty = b.result_type;
                    try b.emit(x, .place);
                    if (ty) |t| {
                        b.result_type = t;
                        b.result_type.?.decorators.@"&" = true;
                    }
                } else {
                    _ = try b.expr(arg, depth + 1);
                    try b.emit(x, if (op == .at) .at else .where);
                }
                return true;
            },
            .@"{}" => {
                const outer = b.block_start;
                const nested = b.in_block;
                b.in_block = true;
                b.block_start = b.locals.items.len;
                defer {
                    b.locals.shrinkRetainingCapacity(b.block_start);
                    b.block_start = outer;
                    b.in_block = nested;
                }
                if (args.len == 0) try b.emit(x, .nothing);
                var varies = false;
                var exits: std.ArrayList(Ast) = .empty;
                defer exits.deinit(b.s.a);
                const pending = b.pending_exit;
                defer b.pending_exit = pending;
                for (args, 0..) |item, i| {
                    // A direct defer always runs on block exit. Emit its
                    // expression after the result, with the final locals.
                    if (item == .call and item.call.len == 2) {
                        const head_op = b.builtin(item.call[0]) catch |err| switch (err) {
                            error.Dynamic => null,
                            else => |e| return e,
                        };
                        if (head_op == .@"defer") {
                            try exits.append(b.s.a, item.call[1]);
                            b.pending_exit = true;
                            if (i + 1 == args.len) try b.emit(item, .nothing);
                            continue;
                        }
                    }
                    const start = b.code.items.len;
                    varies = try b.expr(item, depth + 1) or varies;
                    if (i + 1 == args.len) break;
                    // A discarded alias has no execution-time work.
                    if (b.code.items.len == start + 1) switch (b.code.items[start].op) {
                        .value, .arg, .local, .nothing => {
                            _ = b.code.pop();
                            continue;
                        },
                        else => {},
                    };
                    try b.emit(item, .drop);
                }
                const ty = b.result_type;
                while (exits.pop()) |cleanup| {
                    _ = try b.expr(cleanup, depth + 1);
                    try b.emit(cleanup, .drop);
                    varies = true;
                }
                b.result_type = ty;
                return varies;
            },
            .loop => {
                if (args.len != 1 or b.local_args) return error.Dynamic;
                const outer = b.loop_start;
                const pending = b.pending_exit;
                b.pending_exit = false;
                defer b.pending_exit = pending;
                defer b.loop_start = outer;
                try b.emit(x, .loop);
                b.loop_start = b.code.items.len;
                _ = try b.expr(args[0], depth + 1);
                try b.emit(x, .endloop);
                return true;
            },
            .repeat => {
                if (args.len != 0 or b.pending_exit) return error.Dynamic;
                try b.emit(x, .{ .repeat = b.loop_start orelse return error.Dynamic });
                return true;
            },
            .typeof => {
                if (args.len != 1) return error.Dynamic;
                if (args[0] != .call) {
                    _ = try b.expr(args[0], depth + 1);
                    try b.emit(x, .typeof);
                    return false;
                }
                // A call can suspend while checking its signature. Keep the
                // query active until the entire argument has finished.
                const outer = b.block_start;
                const nested = b.in_block;
                const loop = b.loop_start;
                b.in_block = true;
                b.block_start = b.locals.items.len;
                b.loop_start = null;
                defer {
                    b.locals.shrinkRetainingCapacity(b.block_start);
                    b.block_start = outer;
                    b.in_block = nested;
                    b.loop_start = loop;
                }
                const start = b.code.items.len;
                try b.emit(x, .{ .type_query = 0 });
                _ = try b.expr(args[0], depth + 1);
                b.code.items[start].op.type_query = b.code.items.len;
                b.result_type = b.s.mk(.type);
                return false;
            },
            .compileerror => {
                if (args.len != 1) return error.Dynamic;
                _ = try b.expr(args[0], depth + 1);
                try b.emit(x, .fail);
                return true;
            },
            .@"=" => {
                if (args.len != 2) return error.Dynamic;
                _ = try b.expr(args[0], depth + 1);
                if (b.result_type) |t| if (!t.decorators.@"&") return error.Dynamic;
                _ = try b.expr(args[1], depth + 1);
                try b.emit(x, .assign);
                return true;
            },
            .@"+", .@"-", .@"*", .@"/", .@"%", .@"==", .@"!=", .@"<", .@">", .@"<=", .@">=", .@"<=>", .@"and", .@"or", .xor, .band, .bor, .bxor, .shl, .shr => {
                if (args.len != 2) return error.Dynamic;
                const left = try b.expr(args[0], depth + 1);
                const lhs = b.result_type;
                const right = try b.expr(args[1], depth + 1);
                const rhs = b.result_type;
                try b.emit(x, .{ .binary = op });
                if (!b.replay and b.in_arm and lhs != null and rhs != null and lhs.?.raw != .any and rhs.?.raw != .any)
                    b.result_type = try ops.binaryType(b.s, op, lhs.?, rhs.?, State.srcOf(x));
                return left or right;
            },
            // These forms control evaluation or modify the lexical environment.
            .@"fn", .coroutine, .structure, .@"defer", .thisloop, .yield, .compiles, .outlineast, .fnptr, .@"extern", .using, .this, .returntype, .apply, .import, .@":", .gensym => return error.Dynamic,
            else => {
                var varies = false;
                for (args, 0..) |arg, k| {
                    if (k == 1 and (op == .@"." or op == .offsetof)) {
                        try b.emit(arg, .{ .value = try b.s.astVal(arg) });
                    } else varies = try b.expr(arg, depth + 1) or varies;
                }
                try b.emit(x, .{ .builtin = .{ .op = op, .count = args.len } });
                return varies;
            },
        }
    }

    fn signatureType(b: *Builder, x: Ast, actual: Type, limit: usize) Error!SignatureType {
        if (b.param(x) == null and (b.fixedType(x) catch |err| switch (err) {
            error.Dynamic => false,
            else => |e| return e,
        })) return .{ .fixed = actual };

        var sig: Builder = .{ .s = b.s, .scope = b.scope, .params = b.params, .param_types = b.param_types, .inputs = b.inputs, .replay = true };
        defer sig.locals.deinit(b.s.a);
        defer sig.callbacks.deinit(b.s.a);
        errdefer sig.code.deinit(b.s.a);
        _ = try sig.expr(x, 0);
        if (sig.has_bind or sig.callbacks.items.len != 0) return error.Dynamic;
        for (sig.code.items) |ins| switch (ins.op) {
            .arg => |k| if (k >= limit) return error.Dynamic,
            else => {},
        };
        return .{ .expression = .{ .code = sig.code.items, .site = State.srcOf(x) orelse return error.Dynamic } };
    }

    fn fixedType(b: *Builder, x: Ast) Error!bool {
        if (x != .call) return b.s.plainIs((try b.value(x)).T, .type);
        if (x.call.len == 0) return false;
        return switch (try b.builtin(x.call[0])) {
            .int, .bool, .void, .any, .sint, .uint, .ulonglong => x.call.len == 1,
            .@"volatile", .@"comptime" => x.call.len == 2 and try b.fixedType(x.call[1]),
            else => false,
        };
    }
};

pub fn prepare(s: *State, st: *lower.CallSt) Error!Program {
    const f = st.func;
    if (st.rest != null or st.callee.entries.items.len != f.params.len or st.ptypes.items.len != f.params.len)
        return error.Dynamic;
    if (f.ret == null or f.coroutine or st.R.raw == .inlineast) return error.Dynamic;
    var b: Builder = .{ .s = s, .scope = st.callee, .params = f.params, .param_types = st.ptypes.items, .inputs = st.pvals.items, .replay = f.resolved != null };
    defer b.locals.deinit(s.a);
    errdefer b.callbacks.deinit(s.a);
    errdefer b.code.deinit(s.a);
    const result = try b.signatureType(f.ret.?, st.R, f.params.len);
    errdefer if (result == .expression) s.a.free(result.expression.code);
    const params = try s.a.alloc(SignatureType, f.params.len);
    var initialized: usize = 0;
    errdefer {
        for (params[0..initialized]) |t| if (t == .expression) s.a.free(t.expression.code);
        s.a.free(params);
    }
    const names = try s.a.alloc(SrcRef, f.params.len);
    errdefer s.a.free(names);
    for (f.params, st.ptypes.items, 0..) |p, t, k| {
        if (t.decorators.rest or t.raw == .ast or t.raw == .inlineast) return error.Dynamic;
        params[k] = try b.signatureType(p.call[2], t, k);
        initialized += 1;
        names[k] = p.call[1].id;
    }
    const body = if (f.resolved) |r| r.* else f.body;
    _ = try b.expr(body, 0);
    if (!b.replay and b.branches == 0 and !b.has_bind and !b.has_call) return error.Dynamic;
    return .{ .code = b.code.items, .slots = b.slots, .params = params, .names = names, .result = result, .site = State.srcOf(body) orelse f.loc.get() orelse return error.Dynamic, .conversion = (try s.findName(f.scope, "as")) orelse null, .callbacks = b.callbacks.items };
}

// A macro may generate a different conditional each time. Lower its actual
// expansion in the caller's environment, without caching those local values.
pub fn expanded(s: *State, i: usize) lower.Error!bool {
    const frame = s.fr(i);
    var b: Builder = .{ .s = s, .scope = frame.scope, .params = &.{}, .local_args = true };
    defer b.locals.deinit(s.a);
    errdefer b.code.deinit(s.a);
    _ = b.expr(if (frame.slot) |slot| slot.* else frame.node, 0) catch |err| switch (err) {
        error.Dynamic => {
            b.code.deinit(s.a);
            return false;
        },
        else => |e| return e,
    };
    s.become(i, .compiled, .{ .compiled = .{ .code = b.code.items, .slots = b.slots, .temporary = true } });
    return true;
}

test "an uncached branch reuses code and parameter slots without a new scope" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    const file = "branch.cshl";
    try s.sources.put(s.a, file,
        \\@bind[check, @fn[[n as @int()], @void(), @if[n < 0, @compileerror("negative")]]];
        \\check(1);
    );
    try s.runRoot(file);
    const f = s.functions.items[0];
    const program = f.branch_code.?;
    try std.testing.expect(f.resolved == null);
    var found_jump = false;
    var found_error = false;
    for (program.code) |ins| switch (ins.op) {
        .unless => found_jump = true,
        .fail => found_error = true,
        else => {},
    };
    try std.testing.expect(found_jump and found_error);
    const argument = try Ast.fromValue(s.a, try s.intOf(2), null);
    const items = [_]Ast{ try Ast.fromValue(s.a, try s.fnVal(f.id), null), argument };
    const bindings = s.binding_used;
    try s.pushEval(.{ .call = &items }, s.root, null);
    try s.stEval(0);
    try std.testing.expect(s.fr(0).p.call.callee == f.scope);
    try std.testing.expect(s.fr(0).p.call.prepared == program);
    try s.run(0);
    try std.testing.expectEqual(bindings, s.binding_used);
    try std.testing.expect(s.pop().T.raw == .void);
}

test "branchless local aliases lower once and computed locals use fresh call storage" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    const file = "local.cshl";
    try s.sources.put(s.a, file,
        \\@bind[inc, @fn[[n as @int()], @volatile(@int()), {
        \\  @bind[alias, n];
        \\  @bind[x, @at(@where(alias))];
        \\  @bind[saved, x];
        \\  @unbind[x];
        \\  @bind[x, 1];
        \\  { @bind[x, 100]; x };
        \\  saved = saved + x;
        \\  saved
        \\}]];
        \\inc(1);
    );
    try s.runRoot(file);
    const f = s.functions.items[0];
    const program = f.branch_code.?;
    try std.testing.expectEqual(1, program.slots);
    const bindings = s.binding_used;
    for ([_]i128{ 5, 12 }) |n| {
        const items = [_]Ast{ try Ast.fromValue(s.a, try s.fnVal(f.id), null), try Ast.fromValue(s.a, try s.intOf(n), null) };
        try s.pushEval(.{ .call = &items }, s.root, null);
        try s.run(0);
        try std.testing.expectEqual(n + 1, State.smallIntVal(s.pop()).?);
        try std.testing.expectEqual(bindings, s.binding_used);
    }
}

test "nested call arguments lower and convert left to right on cold and prepared calls" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    const file = "nested.cshl";
    try s.sources.put(s.a, file,
        \\@bind[cell, @at(@where(1))];
        \\@bind[bump, @fn[[], @volatile(@int()), { cell = cell + 1; cell }]];
        \\@bind[pair, @fn[[a as @int(), b as @int()], @volatile(@int()), {
        \\  @bind[tens, a * 10];
        \\  tens + b
        \\}]];
        \\@bind[run, @fn[[], @volatile(@int()),
        \\  pair(cell, bump()) * 100 + pair(bump(), bump())]];
        \\@if[run() != 1234, @compileerror("cold argument order")];
        \\@if[run() != 4567, @compileerror("prepared argument order")];
    );
    try s.runRoot(file);
    const run = s.functions.items[2];
    try std.testing.expect(run.branch_code != null);
    try std.testing.expect(run.resolved == null);
    try std.testing.expect(s.functions.items[1].branch_code != null);
}

test "library array loops execute without their source, lexical environment or new bindings" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    s.engine.mode = .ast;
    const path = "test/lowered-array-call.cshl";
    try s.sources.put(s.a, path,
        \\@using @import @path "lib/arrays.cshl";
        \\@bind[square, @fn[[i as @ulonglong()], @sint(), @as[i * i, @sint()]]];
        \\@bind[other, @fn[[i as @ulonglong()], @sint(), @as[i + 1, @sint()]]];
        \\fill(@sint(), 2, 0 as @sint());
        \\generate(@sint(), 2, square);
        \\other(0);
    );
    try s.runRoot(path);
    const empty = try s.newScope(null, .file, ".");
    var square: ?Val = null;
    var other: ?Val = null;
    var generate: ?Val = null;
    var fill: ?Val = null;
    for (s.functions.items) |f| {
        const name = s.fn_names.get(f.id) orelse continue;
        const dest = if (std.mem.eql(u8, name, "square")) &square else if (std.mem.eql(u8, name, "other")) &other else if (std.mem.eql(u8, name, "generate")) &generate else if (std.mem.eql(u8, name, "fill")) &fill else continue;
        try std.testing.expect(f.branch_code != null);
        dest.* = try s.fnVal(f.id);
        f.scope = empty;
        f.params = &.{};
        f.ret = null;
        f.body = .{ .call = &.{} };
        f.resolved = null;
    }
    const before = s.binding_used;
    const number = try s.newMem(s.mk(.sint));
    State.writeC(number.T, number.loc.mem, 13);
    for ([_]Val{ number, square.?, other.? }, [_]i128{ 13, 36, 7 }) |input, expected| {
        const use_callback = input.T.raw == .Fn;
        const values = [_]Val{
            if (use_callback) generate.? else fill.?,
            try s.typeVal(s.mk(.sint)),
            try s.intOf(7),
            input,
        };
        var items: [4]Ast = undefined;
        for (&items, values) |*x, v| x.* = try Ast.fromValue(s.a, v, null);
        try s.pushEval(.{ .call = &items }, empty, null);
        try s.run(0);
        const result = s.pop();
        try std.testing.expectEqual(7, s.entry(result.T).?.arr.len);
        const last = try ops.get(s, null, result, try s.intOf(6), null);
        try std.testing.expectEqual(expected, State.readC(s.mk(.sint), last.loc.mem));
        try std.testing.expectEqual(before, s.binding_used);
    }
}

test "dependent signatures and reverse-order defers share invocation slots" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    s.engine.mode = .ast;
    const file = "slots.cshl";
    try s.sources.put(s.a, file,
        \\@bind[count, @at(@where(0))];
        \\@bind[choose, @fn[[a as @any(), b as @typeof(a)], @typeof(b), {
        \\  @bind[local, 2];
        \\  @defer count = count * 10 + local;
        \\  @defer count = count * 10 + 1;
        \\  b
        \\}]];
        \\choose(1, 3);
    );
    try s.runRoot(file);
    const f = s.functions.items[0];
    try std.testing.expect(f.branch_code != null);
    f.ret = null;
    f.params = &.{};
    f.resolved = null;
    f.body = .{ .call = &.{} };
    f.scope = try s.newScope(null, .file, ".");
    const before = s.binding_used;
    const items = [_]Ast{
        try Ast.fromValue(s.a, try s.fnVal(f.id), null),
        try Ast.fromValue(s.a, try s.boolVal(false), null),
        try Ast.fromValue(s.a, try s.boolVal(true), null),
    };
    try s.pushEval(.{ .call = &items }, f.scope, null);
    try s.run(0);
    try std.testing.expect(try s.boolOf(null, s.pop(), null));
    try std.testing.expectEqual(before, s.binding_used);
    for (f.branch_code.?.code) |ins| {
        if (ins.op == .value and ins.op.value.T.decorators.@"&") {
            try std.testing.expectEqual(1212, State.smallIntVal(ins.op.value).?);
            return;
        }
    }
    return error.TestUnexpectedResult;
}

test "square stays lowered when its overloaded cast runs through the evaluator" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    s.engine.mode = .ast;
    try s.runRoot("test/arrays.cshl");
    for (s.functions.items) |f| {
        const name = s.fn_names.get(f.id) orelse continue;
        if (!std.mem.eql(u8, name, "square")) continue;
        const program = f.branch_code orelse return error.TestUnexpectedResult;
        const target = program.code[0].op.invoke.target;
        try std.testing.expectEqualStrings("convert_as", s.fn_names.get(target.id).?);
        // A subsequent call must work even with the caller's source removed.
        f.params = &.{};
        f.ret = null;
        f.body = .{ .call = &.{} };
        f.resolved = null;
        const input = try s.newMem(s.mk(.ulonglong));
        State.writeC(input.T, input.loc.mem, 9);
        const items = [_]Ast{ try Ast.fromValue(s.a, try s.fnVal(f.id), null), try Ast.fromValue(s.a, input, null) };
        try s.pushEval(.{ .call = &items }, s.root, null);
        try s.run(0);
        const result = s.pop();
        try std.testing.expectEqual(81, State.readC(result.T, result.loc.mem));
        return;
    }
    return error.TestUnexpectedResult;
}

test "the callee chooses syntax or evaluation independently for each argument" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    s.engine.mode = .ast;
    const file = "dependent.cshl";
    try s.sources.put(s.a, file,
        \\@bind[n, @at(@where(0))];
        \\@bind[bump, @fn[[], @volatile(@int()), { n = n + 1; n }]];
        \\@bind[pick, @fn[[syntax as @bool(), x as @if[syntax, @ast(), @int()], after as @int()],
        \\  @volatile(@int()), @if[syntax, @len(x), x] + after]];
        \\@bind[run, @fn[[flag as @bool()], @volatile(@int()), pick(flag, bump(), bump())]];
        \\@if[run(1 == 1) != 2, @compileerror("syntax argument ran")];
        \\@if[run(1 != 1) != 5, @compileerror("value arguments ran out of order")];
        \\@if[run(1 == 1) != 5, @compileerror("lost syntax on replay")];
        \\@if[n != 4, @compileerror("wrong number of argument evaluations")];
    );
    try s.runRoot(file);
    try std.testing.expect(s.functions.items[2].branch_code != null);
}

test "lowered typeof checks runtime signatures, runs comptime calls and ends at the operand" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    s.engine.mode = .ast;
    const file = "type-query.cshl";
    try s.sources.put(s.a, file,
        \\@bind[n, @at(@where(0))];
        \\@bind[runtime, @fn[[], @sint(), { n = n + 10; 0 }]];
        \\@bind[ct, @fn[[], @volatile(@int()), { n = n + 1; 0 }]];
        \\@bind[query, @fn[[], @void(), {
        \\  @if[@typeof(runtime()) != @sint(), @compileerror("wrong return type")];
        \\  @typeof(ct());
        \\  runtime();
        \\}]];
        \\query();
        \\@if[n != 11, @compileerror("wrong first count")];
        \\query();
        \\@if[n != 22, @compileerror("wrong second count")];
    );
    try s.runRoot(file);
    try std.testing.expect(s.functions.items[2].branch_code != null);
}

test "an overloaded dot keeps an unbound field name as syntax in both arms" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    s.engine.mode = .ast;
    const file = "member.cshl";
    try s.sources.put(s.a, file,
        \\@bind[count, @at(@where(0))];
        \\@bind[next, @fn[[], @volatile(@int()), { count = count + 1; count }]];
        \\@bind[inline, @inlineast()];
        \\@bind[member, @fn[[v as @ast(), name as @ast()], inline,
        \\  @if[@ast_stringeq(name, "provides"), '(`v + `v), @compileerror("wrong member")]]];
        \\`'@bind[`@id("."), member];
        \\@bind[read, @fn[[flag as @bool()], @volatile(@int()), @if[flag, next().provides, 0]]];
        \\@if[read(1 != 1) != 0, @compileerror("unexpected branch")];
        \\@if[read(1 == 1) != 2, @compileerror("wrong result")];
        \\@if[count != 1, @compileerror("receiver evaluated twice")];
    );
    try s.runRoot(file);
    try std.testing.expect(s.functions.items[2].branch_code != null);
}
