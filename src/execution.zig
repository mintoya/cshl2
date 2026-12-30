//! Execution of closed, typed functions during semantic evaluation.
//! Lower in a scratch State: speculative diagnostics, versions and constant
//! data must never leak into the C program or the caller's evaluator.
const std = @import("std");
const lower = @import("lower.zig");
const call = @import("call.zig");
const vm = @import("interpreter.zig");
const types = @import("types.zig");
const Ast = @import("ast.zig").Ast;
const State = lower.State;
const Function = lower.Function;
const Type = types.Type;
const B = types.BuiltinTypes;
const Error = lower.Error || error{Unsupported};

pub const Mode = enum { ast, ir };

pub const Engine = struct {
    mode: Mode = .ir,
    programs: std.AutoHashMapUnmanaged(*Function, ?*Program) = .empty,
    compiled: usize = 0,
    interpreted: usize = 0,
    prepare_ns: u64 = 0,
    run_ns: u64 = 0,
    lower_ns: u64 = 0,
    codegen_ns: u64 = 0,
    frame_bytes: usize = 0,
    retries: usize = 0,

    pub fn execute(e: *Engine, s: *State, st: *lower.CallSt) lower.Error!?lower.Val {
        if (e.mode == .ast or s.seen != null or st.func.coroutine or st.sig != null or st.program or
            st.func.constructor != null or st.rest != null or st.R.decorators.@"&" or s.isPtr(st.R)) return null;
        const func = st.func;
        const entry = try e.programs.getOrPut(s.a, func);
        if (!entry.found_existing) {
            entry.value_ptr.* = null;
            const start = if (s.prof != null) std.Io.Timestamp.now(s.io, .awake) else null;
            const program = compile(s, st) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                error.Unsupported, error.CompileError => null,
            };
            e.prepare_ns += elapsed(s, start);
            if (program) |p| {
                e.compiled += 1;
                e.frame_bytes += p.code.frame.len;
                entry.value_ptr.* = p;
            }
        }
        const p = entry.value_ptr.* orelse return null;
        if (!p.matches(st)) return null;
        const start = if (s.prof != null) std.Io.Timestamp.now(s.io, .awake) else null;
        defer e.run_ns += elapsed(s, start);
        const out = try s.newMem(st.R);
        if (!p.code.run(st.pvals.items, out.loc.mem)) {
            e.retries += 1;
            return null;
        }
        e.interpreted += 1;
        return out;
    }

    fn elapsed(s: *State, start: ?std.Io.Timestamp) u64 {
        if (start == null) return 0;
        return @intCast(@max(0, start.?.durationTo(std.Io.Timestamp.now(s.io, .awake)).nanoseconds));
    }
};

const Guard = struct { func: *Function, sym: lower.Sym, val: lower.Val };
const Program = struct {
    guards: []const Guard,
    args: []const Type,
    result: Type,
    code: vm.Program,

    fn matches(p: *Program, st: *lower.CallSt) bool {
        if (!State.teq(p.result, st.R) or p.args.len != st.pvals.items.len) return false;
        for (p.args, st.pvals.items) |t, v| if (v.loc != .mem or !State.teq(t, v.T)) return false;
        for (p.guards) |g| {
            const v = (State.findAt(g.func.scope, g.sym, g.func.seq) orelse return false) orelse return false;
            if (v.loc != .mem or v.loc.mem != g.val.loc.mem or !State.teq(v.T, g.val.T)) return false;
        }
        return true;
    }
};

// Only by-value machine integers, booleans and fixed byte arrays cross the
// boundary. No type indices, decorators or host pointers cross States.
fn transfer(src: *State, dst: *State, t: Type) Error!Type {
    if (src.isPtr(t) or t.decorators.@"&" or src.levels(t)[0].@"volatile" or src.levels(t)[0].@"const") return error.Unsupported;
    if (src.isCInt(t) or t.raw == .bool) return dst.mk(t.raw);
    const e = src.entry(t) orelse return error.Unsupported;
    if (e != .arr or e.arr.len == 0 or e.arr.len > vm.max_frame or !src.plainIs(e.arr.elem, .uchar)) return error.Unsupported;
    return dst.arrOf(e.arr.len, dst.mk(.uchar));
}

fn compile(s: *State, st: *lower.CallSt) Error!*Program {
    if (st.pvals.items.len > 255 or st.pvals.items.len != st.func.params.len or st.callee.entries.items.len != st.func.params.len) return error.Unsupported;
    for (st.ptypes.items, st.pvals.items) |pt, v| {
        if (pt.decorators.@"&" or v.loc != .mem or !State.teq(pt, v.T) or s.isCt(pt)) return error.Unsupported;
    }
    if (st.R.raw == .any or st.R.raw == .void or st.R.raw.get_comptime() != null) return error.Unsupported;
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const child = try State.create(arena.allocator(), s.io);
    child.engine.mode = .ast;
    child.building_ir = true;
    var env: Environment = .{ .src = s, .dst = child };
    const result = try transfer(s, child, st.R);
    const args = try child.a.alloc(Type, st.ptypes.items.len);
    for (args, st.ptypes.items) |*out, t| out.* = try transfer(s, child, t);
    const f = try env.copyFunction(st.func, true);
    const lower_start = if (s.prof != null) std.Io.Timestamp.now(s.io, .awake) else null;
    const ver = try child.newVersion(f, args, result);
    ver.given = result;
    const scope = try child.newScope(f.scope, .func, ".");
    scope.ret = result;
    for (args, f.params, 0..) |t, param, k| {
        try child.bindId(scope, param.call[1].id, try call.runtimeParam(child, ver, t, @intCast(k)), null);
    }
    try child.pushEval(f.body, scope, ver);
    try child.run(0);
    try call.returnValue(child, ver, child.pop(), result, null);
    s.engine.lower_ns += Engine.elapsed(s, lower_start);
    const codegen_start = if (s.prof != null) std.Io.Timestamp.now(s.io, .awake) else null;
    defer s.engine.codegen_ns += Engine.elapsed(s, codegen_start);
    const p = try s.a.create(Program);
    p.* = .{
        .args = try s.a.dupe(Type, st.ptypes.items),
        .result = st.R,
        .guards = try s.a.dupe(Guard, env.guards.items),
        .code = try vm.prepare(child, ver, s.a),
    };
    return p;
}

// Import only immutable type names, builtin operators and direct callees.
// Copying the lexical environment wholesale could run arbitrary macros twice.
const Environment = struct {
    src: *State,
    dst: *State,
    guards: std.ArrayList(Guard) = .empty,
    active: std.ArrayList(*Function) = .empty,
    scan_depth: usize = 0,
    copied: std.AutoHashMapUnmanaged(*Function, *Function) = .empty,

    fn copyFunction(e: *Environment, f: *Function, root: bool) Error!*Function {
        if (f.coroutine or f.constructor != null or e.active.items.len >= 32 or
            std.mem.indexOfScalar(*Function, e.active.items, f) != null) return error.Unsupported;
        if (e.copied.get(f)) |known| return known;
        const s = e.dst;
        try e.active.append(s.a, f);
        defer _ = e.active.pop();
        const scope = try s.child(s.root, .block);
        const out = try s.new(Function, .{ .id = @intCast(s.functions.items.len), .scope = scope, .params = f.params, .ret = f.ret, .body = f.body, .loc = f.loc });
        try s.functions.append(s.a, out);
        // A root call has evaluated its own signature already. Nested calls
        // must have plain runtime signatures and builtin argument conversion.
        if (!root) {
            for (f.params) |param| try e.scan(f, scope, param.call[2], true);
            try e.scan(f, scope, f.ret orelse return error.Unsupported, true);
            try e.importName(f, scope, "as", true);
        }
        try e.scan(f, scope, f.body, false);
        try e.copied.put(s.a, f, out);
        return out;
    }

    fn scan(e: *Environment, f: *Function, scope: *lower.Scope, x: Ast, signature: bool) Error!void {
        if (e.scan_depth >= 128) return error.Unsupported;
        e.scan_depth += 1;
        defer e.scan_depth -= 1;
        switch (x) {
            .id => |id| {
                const name = id.gets();
                if (name.len > 1 and name[0] == '@') {
                    const b = State.builtinNamed(name[1..]) orelse return error.Unsupported;
                    if (!allowed(b, signature)) return error.Unsupported;
                } else try e.importName(f, scope, name, signature);
            },
            .call => |items| {
                if (items.len == 0 or items[0] != .id) return error.Unsupported;
                for (items) |item| try e.scan(f, scope, item, signature);
            },
            .nil, .num => {},
            else => return error.Unsupported,
        }
    }

    fn importName(e: *Environment, f: *Function, scope: *lower.Scope, name: []const u8, signature: bool) Error!void {
        const sym = try e.src.symOf(name);
        const v = (State.findAt(f.scope, sym, f.seq) orelse return) orelse return error.Unsupported;
        if (v.loc != .mem or v.T.decorators.@"&") return error.Unsupported;
        const s = e.dst;
        if (scope.ownBinding(try s.symOf(name)) != null) return;
        const imported = if (e.src.plainIs(v.T, .builtin)) blk: {
            const b = State.rd(B, v).*;
            if (!allowed(b, signature)) return error.Unsupported;
            break :blk try s.builtinVal(b);
        } else if (e.src.plainIs(v.T, .type)) blk: {
            const t = State.rd(Type, v).*;
            if (e.src.isCt(t)) return error.Unsupported;
            break :blk try s.typeVal(try transfer(e.src, s, t));
        } else if (!signature and e.src.plainIs(v.T, .Fn)) blk: {
            const target = e.src.functions.items[State.rd(u32, v).*];
            break :blk try s.fnVal((try e.copyFunction(target, false)).id);
        } else return error.Unsupported;
        try e.guards.append(s.a, .{ .func = f, .sym = sym, .val = v });
        try s.bind(scope, name, imported, null);
    }

    fn allowed(b: B, signature: bool) bool {
        return switch (b) {
            .schar, .uchar, .sshort, .ushort, .sint, .uint, .slong, .ulong, .slonglong, .ulonglong, .bool, .arr => true,
            .@"{}", .unfold, .bind, .where, .at, .@"=", .as, .@"if", .loop, .repeat, .len, .get, .zero, .@"+", .@"-", .@"*", .@"/", .@"%", .band, .bor, .bxor, .shl, .shr, .@"==", .@"!=", .@"<", .@"<=", .@">", .@">=", .@"<=>", .@"and", .@"or", .xor => !signature or b == .as,
            else => false,
        };
    }
};

fn check(source: []const u8, mode: Mode, programs: usize, calls: usize, retries: usize) !void {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    if (mode == .ast) s.engine.mode = .ast;
    try s.sources.put(s.a, "ir.cshl", source);
    try s.runRoot("ir.cshl");
    if (mode != .ast) {
        try std.testing.expectEqual(programs, s.engine.compiled);
        try std.testing.expectEqual(calls, s.engine.interpreted);
        try std.testing.expectEqual(retries, s.engine.retries);
    }
    // Speculative versions and constants are private to the scratch state.
    try std.testing.expectEqual(1, s.versions.items.len);
    try std.testing.expectEqual(0, s.rom.items.len);
}

test "integer widths, branches, checked traps and result caching" {
    const source =
        \\@bind[add, @fn[[x as @uchar()], @uchar(), x + 1]];
        \\@if[add(255) != 0, @compileerror("overflow")];
        \\@if[add(1) != 2, @compileerror("reuse")];
        \\@bind[neg, @fn[[x as @sint()], @sint(), @if[x < 0, 0 - x, x]]];
        \\@if[neg(0 - 3) != 3, @compileerror("negative")];
        \\@if[neg(32) != 32, @compileerror("branch")];
        \\@bind[ext, @fn[[x as @schar()], @slonglong(), x]];
        \\@if[ext(0 - 2) != (0 - 2), @compileerror("sign")];
        \\@bind[div, @fn[[x as @uint()], @uint(), 99 / x]];
        \\@if[div(3) != 33, @compileerror("divide")];
        \\@if[@compiles(div(0)), @compileerror("trap")];
        \\@bind[read, @fn[[x as @arr[3,@uchar()], i as @uint()], @uchar(), @get[x,i]]];
        \\@if[read("abc", 2) != 99, @compileerror("lookup")];
        \\@if[@compiles(read("abc",3)), @compileerror("out of bounds")];
        \\@bind[con, @fn[[x as @uint()], @comptime(@uint()), x + 1]];
        \\@if[con(3) != 4, @compileerror("ct")];
        \\@if[con(3) != 4, @compileerror("ct cache")];
        \\@bind[discard, @fn[[a as @arr[3,@uchar()], i as @uint()], @uint(), { @get[a,i]; i }]];
        \\@if[@compiles(discard("abc",9)), @compileerror("missed index")];
    ;
    for ([_]Mode{ .ast, .ir }) |mode| try check(source, mode, 7, 8, 3);
}

test "direct calls and checked byte arrays round trip" {
    const source = @embedFile("bench/nibbles.in");
    for ([_]Mode{ .ast, .ir }) |mode| try check(source, mode, 2, 2, 0);
}

test "mutable captures and compile-time local writes stay on the evaluator" {
    const source =
        \\@bind[count,@at(@where(0 as @uint()))];
        \\@bind[bump,@fn[[],@uint(),{count = count + 1; count}]];
        \\@if[bump() != 1,@compileerror("missing write")];
        \\@if[bump() != 2,@compileerror("stale read")];
        \\@bind[local,@fn[[],@uint(),{
        \\    @bind[i,@at(@where(0))];
        \\    @loop @if[i < 3, {i = i + 1; @repeat()}];
        \\    i
        \\}]];
        \\@if[local() != 3,@compileerror("incorrect compile-time loop")];
        \\@bind[leak, @fn[[n as @uint()], @uint(), {
        \\  @if[n == 1,@bind[tmp,n]];
        \\  tmp
        \\}]];
        \\@if[@compiles(leak(0)),@compileerror("conditional binding leaked")];
    ;
    for ([_]Mode{ .ast, .ir }) |mode| try check(source, mode, 0, 0, 0);
}

test "operator rebinding invalidates prepared code and wide shifts preserve semantics" {
    const source =
        \\@bind[eq, @fn[[a as @sint()], @bool(), a == 1]];
        \\@if[eq(1) != (1 == 1), @compileerror("wrong equality")];
        \\@bind[wide, @fn[[n as @ulonglong()], @ulonglong(), {
        \\    @bind[x, @at(@where(1 as @ulonglong()))];
        \\    x = x + 1;
        \\    x + (x shl n)
        \\}]];
        \\@if[wide(64) != 2, @compileerror("shift masked or stale frame")];
        \\`'@bind[`@id("=="), @fn[[a as @sint(), b as @int()], @comptime(@bool()), 0 != 0]];
        \\@if[eq(1), @compileerror("stale operator")];
    ;
    for ([_]Mode{ .ast, .ir }) |mode| try check(source, mode, 2, 2, 0);
}
