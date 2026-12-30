//! An interpreted instance only needs its backing allocations. A final run of
//! method declarations cannot feed any later initializer. Learn that suffix
//! on the first interpreted call, including declarations produced by macros.
//! Unknown operations end the candidate suffix, never the evaluation.
const std = @import("std");
const lower = @import("lower.zig");
const State = lower.State;
const Scope = lower.Scope;
const Sym = lower.Sym;
const Val = lower.Val;
const Ast = @import("ast.zig").Ast;
const SrcRef = @import("ast.zig").SrcRef;
const B = @import("types.zig").BuiltinTypes;

const Guard = struct {
    // null denotes the new instance scope. Macro definitions have a fixed
    // lexical parent, but an operator there can still be rebound.
    scope: ?*Scope,
    seen: ?u64,
    sym: Sym,
    value: Val,
};

pub const Tail = struct {
    start: usize,
    guards: []const Guard,
    names: []const Sym,
    serials: u32,

    pub fn matches(t: Tail, scope: *Scope) bool {
        for (t.names) |name| if (scope.ownBinding(name) != null) return false;
        for (t.guards) |g| {
            const v = (State.findAt(g.scope orelse scope, g.sym, g.seen) orelse return false) orelse return false;
            if (v.loc != .mem or v.loc.mem != g.value.loc.mem or !State.teq(v.T, g.value.T)) return false;
        }
        return true;
    }
};

pub const Probe = struct {
    scope: *Scope,
    functions: usize,
    alloc: u64 = 0,
    start: usize = 0,
    serial: u32 = 0,
    guards: std.ArrayList(Guard) = .empty,
    names: std.ArrayList(Sym) = .empty,

    pub fn begin(p: *Probe, s: *State, index: usize) void {
        // A closure created earlier might escape with this scope and look
        // up a method after construction.
        if (s.functions.items.len != p.functions) return;
        p.alloc = s.alloc_seq;
        p.start = index;
        p.serial = s.serial;
        p.guards.clearRetainingCapacity();
        p.names.clearRetainingCapacity();
        s.probe = p;
    }

    pub fn finish(p: *Probe, s: *State) ?Tail {
        if (s.probe != p) return null;
        s.probe = null;
        if (p.names.items.len == 0) return null;
        return .{ .start = p.start, .guards = p.guards.items, .names = p.names.items, .serials = s.serial - p.serial };
    }

    pub fn read(p: *Probe, s: *State, scope: *Scope, id: SrcRef, v: Val) !void {
        const sym = try s.symOfRef(id);
        var sc = scope;
        while (sc != p.scope) : (sc = sc.parent orelse return stop(s)) {
            // Parameters and temporaries local to a syntax macro are derived
            // from its input syntax. No other calls are admitted.
            if (sc.ownBinding(sym) != null) return;
            if (sc.kind == .func) break;
        }
        if (id.src.* == .memory) return stop(s);
        if (v.loc != .mem or !(s.plainIs(v.T, .builtin) or s.plainIs(v.T, .Fn))) return stop(s);
        const parent = if (sc == p.scope) null else sc.parent;
        for (p.guards.items) |g| if (g.scope == parent and g.seen == sc.seen and g.sym == sym) return;
        try p.guards.append(s.a, .{ .scope = parent, .seen = sc.seen, .sym = sym, .value = v });
    }

    fn stop(s: *State) void {
        s.probe = null;
    }

    pub fn builtin(p: *Probe, s: *State, scope: *Scope, b: B) void {
        switch (b) {
            .@"fn", .bind, .unbind, .unfold, .@"{}" => {},
            // Only the syntax macro may have scratch storage. The constructor
            // itself must do nothing except create and bind methods.
            .@"if", .get, .len, .ast_stringeq, .@"==", .@"!=", .@"or", .@"=", .where, .at, .as, .typeof, .iscomptime, .unqualified, .@"comptime", .gensym => {
                var sc = scope;
                while (sc != p.scope) : (sc = sc.parent orelse return stop(s)) {
                    if (sc.kind == .func) return;
                }
                stop(s);
            },
            else => stop(s),
        }
    }

    // Syntax macros may write local temporaries, but must not depend on
    // generated spellings, addresses, or function identities.
    pub fn operands(p: *Probe, s: *State, scope: *Scope, b: B, args: []const Val) void {
        if (args.len == 0) return;
        const v = args[0];
        switch (b) {
            .as => if (s.isPtr(v.T)) stop(s),
            .@"=" => {
                if (v.loc != .mem) return stop(s);
                const place = s.allocOf(@intFromPtr(v.loc.mem)) orelse return stop(s);
                if (place.seq < p.alloc) stop(s);
            },
            .@"==", .@"!=" => for (args) |a| {
                if (s.isPtr(a.T) or (a.T.raw != .bool and a.T.raw != .int and !s.isCInt(a.T))) return stop(s);
            },
            .ast_stringeq, .bind, .unbind => {
                if (v.T.raw != .ast or s.isPtr(v.T)) return stop(s);
                const node = State.rd(Ast, v).*;
                if (node == .call) return stop(s);
                if (node == .id and node.id.src.* == .memory and
                    (b == .ast_stringeq or scope == p.scope)) stop(s);
            },
            else => {},
        }
    }

    pub fn bind(p: *Probe, s: *State, scope: *Scope, sym: Sym, v: Val) !void {
        if (scope != p.scope) return;
        if (!s.plainIs(v.T, .Fn) or scope.ownBinding(sym) != null) return stop(s);
        try p.names.append(s.a, sym);
    }

    pub fn unbind(p: *Probe, s: *State, scope: *Scope, sym: Sym) void {
        if (scope != p.scope or std.mem.indexOfScalar(Sym, p.names.items, sym) == null) stop(s);
    }
};
