//! Memoize only macros that transform syntax using pure builtins. A cache
//! entry saves the expansion, never the value of running it in the caller.
const std = @import("std");
const lower = @import("lower.zig");
const quote = @import("quote.zig");
const call = @import("call.zig");
const State = lower.State;
const Ast = @import("ast.zig").Ast;
const B = @import("types.zig").BuiltinTypes;
const Allocator = std.mem.Allocator;

const Operator = struct { name: []const u8, builtin: B };

pub const Cache = struct {
    // Once arity is checked, a direct call's immutable slice is identified
    // by its first element, including the original argument locations.
    entries: std.AutoHashMapUnmanaged(*const Ast, Ast) = .empty,
    operators: []const Operator,

    pub fn put(c: *Cache, a: Allocator, items: []const Ast, x: Ast) Allocator.Error!void {
        try c.entries.put(a, &items[0], x);
    }
};

pub const Policy = union(enum) {
    unchecked,
    dynamic,
    // Literal @ast() parameters and an @inlineast() result. Only a
    // syntax-only body gets a cache.
    syntax: ?*Cache,
};

/// Direct calls supply exactly the syntax at the call site. Methods,
/// overloaded receivers and @apply can also pass values.
pub fn start(s: *State, i: usize, func: *lower.Function, items: []const Ast) lower.Error!bool {
    // Preserve language server observations. Check arity before looking
    // up the call, since slices made by @get can share a start.
    if (s.seen != null or func.params.len != items.len - 1) return false;
    if (func.expansions == .unchecked) func.expansions = try check(s, func);
    if (func.expansions != .syntax) return false;
    // A constructor probe needs to see the operators the macro reads.
    var cache = if (s.probe == null) func.expansions.syntax else null;
    if (cache) |c| {
        // Even {} and == can be rebound after the macro was defined.
        if (!try matches(s, func, c.operators)) {
            cache = null;
        } else if (c.entries.get(&items[0])) |x| {
            if (s.prof) |p| {
                p.modes[0] += 1;
                p.macro_hits += 1;
            }
            try s.expand(i, x, true);
            return true;
        }
    }
    // The literal signature needs no evaluation or argument conversion.
    try call.startCall(s, i, func, &.{}, false);
    const st = s.fr(i).p.call;
    const at = State.srcOf(s.fr(i).node);
    for (func.params, items[1..]) |p, arg|
        try s.bindId(st.callee, p.call[1].id, try s.astVal(arg), at);
    st.expansion_cache = cache;
    st.direct_macro = true;
    st.mode = .macro;
    st.R = s.mk(.inlineast);
    try s.startFunctionBody(i, st.callee, null);
    return true;
}

fn matches(s: *State, func: *lower.Function, operators: []const Operator) lower.Error!bool {
    for (operators) |op| {
        const v = (State.findAt(func.scope, try s.symOf(op.name), func.seq) orelse return false) orelse return false;
        if (v.loc != .mem or !s.plainIs(v.T, .builtin) or State.rd(B, v).* != op.builtin) return false;
    }
    return true;
}

fn literal(x: Ast, name: []const u8) bool {
    return x == .call and x.call.len == 1 and State.isId(x.call[0], name);
}

fn check(s: *State, func: *lower.Function) lower.Error!Policy {
    // A computed signature can itself have effects or introduce bindings.
    if (func.coroutine or !literal(func.ret orelse return .dynamic, "@inlineast")) return .dynamic;
    for (func.params) |p| if (!literal(p.call[2], "@ast")) return .dynamic;
    var c: Check = .{ .state = s, .params = func.params };
    if (!try c.expr(func.body)) return .{ .syntax = null };
    return .{ .syntax = try s.new(Cache, .{ .operators = c.operators.items }) };
}

const Check = struct {
    state: *State,
    params: []const Ast,
    operators: std.ArrayList(Operator) = .empty,

    fn parameter(c: *Check, node: Ast) bool {
        for (c.params) |p| if (State.isId(node, p.call[1].id.gets())) return true;
        return false;
    }

    fn template(c: *Check, x: Ast, name: []const u8, bound: bool) lower.Error!bool {
        if (x != .call or x.call.len == 0) return true;
        const h = x.call[0];
        if (State.isId(h, "'") or State.isId(h, "^") or State.isId(h, "\\")) return false;
        if (State.isId(h, "`")) {
            if (x.call.len != 2) return false;
            if (State.isId(x.call[1], name)) return bound;
            return c.expr(x.call[1]);
        }
        var visible = bound;
        for (x.call) |child| {
            if (State.isId(h, "{}") and child == .call and child.call.len == 3 and
                State.isId(child.call[0], "@bind"))
            {
                const id = child.call[1];
                if (id == .call and id.call.len == 2 and State.isId(id.call[0], "`") and State.isId(id.call[1], name)) {
                    if (!try c.template(child.call[2], name, visible)) return false;
                    visible = true;
                    continue;
                }
            }
            if (!try c.template(child, name, visible)) return false;
        }
        return true;
    }

    fn expr(c: *Check, x: Ast) lower.Error!bool {
        if (x != .call) return x != .id or c.parameter(x);
        const items = x.call;
        if (items.len == 0) return false;
        if (items[0] == .val and c.state.plainIs(items[0].val.ty, .builtin)) {
            if (!pure(State.rd(B, items[0].val.value()).*)) return false;
            for (items[1..]) |item| if (!try c.expr(item)) return false;
            return true;
        }
        if (items[0] != .id) return false;
        if (State.isId(items[0], "'")) {
            // Only the splices are evaluated. A nested splice can build
            // new code to run, which we cannot check in advance.
            if (items.len != 2) return false;
            const plan = try quote.planFor(c.state, &items[1]);
            for (plan.jobs) |job| {
                if (job.embed or job.expr != .literal or !try c.expr(job.expr.literal)) return false;
            }
            return true;
        }
        const name = items[0].id.gets();
        const direct = name.len > 1 and name[0] == '@';
        const b = if (State.isId(items[0], "[]")) B.unfold else State.builtinNamed(if (direct) name[1..] else name) orelse return false;
        if (!pure(b)) return false;
        if (!direct) {
            if (c.parameter(items[0])) return false;
            for (c.operators.items) |op| {
                if (std.mem.eql(u8, op.name, name)) break;
            } else try c.operators.append(c.state.a, .{ .name = name, .builtin = b });
        }
        for (items[1..]) |item| if (!try c.expr(item)) return false;
        return true;
    }
};

fn pure(b: B) bool {
    return switch (b) {
        .@"{}", .unfold, .@"if", .compileerror, .get, .len, .ast_stringeq, .@"==", .@"!=" => true,
        else => false,
    };
}

fn isCall(s: *State, x: Ast, b: B) bool {
    if (x != .call or x.call.len == 0) return false;
    const h = x.call[0];
    return h == .val and s.plainIs(h.val.ty, .builtin) and State.rd(B, h.val.value()).* == b;
}

// Once nested declarations have expanded, a syntax macro can have a
// generated name used solely as the private binding of a quoted block.
// Its lifetime is the expansion site. A returned name must stay fresh.
pub fn privateTemplate(s: *State, f: *lower.Function) lower.Error!bool {
    if (f.private_template) |ok| return ok;
    const body = f.resolved orelse return false;
    f.private_template = false;
    if (!isCall(s, body.*, .@"{}") or body.call.len < 3) return false;
    const end = body.call.len - 1;
    const result = body.call[end];
    if (result != .call or result.call.len != 2 or !State.isId(result.call[0], "'")) return false;
    const decl = body.call[end - 1];
    if (!isCall(s, decl, .bind) or decl.call.len != 3 or decl.call[1] != .id or
        !isCall(s, decl.call[2], .gensym)) return false;
    var check_body: Check = .{ .state = s, .params = f.params };
    defer check_body.operators.deinit(s.a);
    for (body.call[1 .. end - 1]) |item| if (!try check_body.expr(item)) return false;
    const name = decl.call[1].id.gets();
    if (!try check_body.template(result.call[1], name, false)) return false;
    f.private_template = check_body.operators.items.len == 0;
    return f.private_template.?;
}

test "library let is inlined at both declaration sites in generate and fill" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    try s.runRoot("test/arrays.cshl");
    var checked: usize = 0;
    for (s.functions.items) |f| {
        const name = s.fn_names.get(f.id) orelse continue;
        if (!std.mem.eql(u8, name, "generate") and !std.mem.eql(u8, name, "fill")) continue;
        const body = f.resolved.?.call;
        for ([_][]const u8{ "out", "i" }, 1..) |local, k| {
            try std.testing.expect(State.isId(f.body.call[k].call[0], "let"));
            try std.testing.expect(isCall(s, body[k], .bind));
            try std.testing.expect(State.isId(body[k].call[1], local));
            try std.testing.expect(isCall(s, body[k].call[2], .at));
        }
        checked += 1;
    }
    try std.testing.expectEqual(2, checked);
}
