//! Values: conversion, assignment, operators, and the places inside values.
const std = @import("std");
const Allocator = std.mem.Allocator;
const List = std.ArrayList;
const astm = @import("ast.zig");
const Ast = astm.Ast;
const SrcRef = astm.SrcRef;
const types = @import("types.zig");
const Type = types.Type;
const TypeIdx = types.TypeIdx;
const TypeMap = types.TypeMap;
const Decor = types.Decor;
const B = types.BuiltinTypes;
const irm = @import("ir.zig");
const Reg = irm.IrNode.Reg;
const cir = irm.c;
const BigConst = std.math.big.int.Const;
const BigM = std.math.big.int.Managed;
const lower = @import("lower.zig");
const State = lower.State;
const Val = lower.Val;
const Version = lower.Version;
const Scope = lower.Scope;
const Function = lower.Function;
const Arg = lower.Arg;
const Error = lower.Error;
const ops = @import("ops.zig");
const builtins = @import("builtins.zig");
const call = @import("call.zig");
const quote = @import("quote.zig");
const fmt = @import("fmt.zig");
const deref = State.deref;
const rd = State.rd;
const readC = State.readC;
const writeC = State.writeC;
const fitsC = State.fitsC;
const readPtr = State.readPtr;
const regVal = State.regVal;
const srcOf = State.srcOf;
const isId = State.isId;
const isSigned = State.isSigned;
const isUser = State.isUser;
const teq = State.teq;
const builtinNamed = State.builtinNamed;
const Field = State.Field;
const CallSt = lower.CallSt;
const ApplySt = lower.ApplySt;
const QuoteSt = lower.QuoteSt;
const BargsSt = lower.BargsSt;
const FileSt = lower.FileSt;
const MethodSt = lower.MethodSt;

/// v as a value: a reference gives what it refers to now, a copy, since the
/// place can change after; any other value is one already, and nothing
/// changes it
pub fn value(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error!Val {
    if (v.T.decorators.@"&") return copy(self, cx, v, at);
    return v;
}

/// a place holding v: a reference is one; any other value is only a value,
/// so it's put in new storage of its own
pub fn placeOf(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error!Val {
    if (v.T.decorators.@"&") return v;
    var c = try copy(self, cx, v, at);
    c.T.decorators.@"&" = true;
    return c;
}

/// v's address: a reference's is where it refers to, any other value's is
/// a copy's.
pub fn where(self: *State, cx: ?*Version, val: Val, at: ?SrcRef) Error!Val {
    const v = try placeOf(self, cx, val, at);
    const t = deref(v.T);
    const pt = try self.ptrTo(t);
    switch (v.loc) {
        .mem => |m| {
            if (cx == null or self.isCt(t)) return self.of(pt, usize, @intFromPtr(m));
            return regVal(cx.?, try self.addrOf(cx, v, at), pt, false);
        },
        .reg => {
            try self.use(cx, v, at);
            return regVal(cx.?, try self.addrOf(cx, v, at), pt, false);
        },
    }
}

pub fn atPtr(self: *State, cx: ?*Version, p: Val, src: ?SrcRef) Error!Val {
    const t = deref(p.T);
    if (!self.isPtr(t)) return self.fail(src, "@at takes a pointer, not a {f}", .{fmt.fmtT(self, t)});
    var pt = try self.pointee(t);
    pt.decorators.@"&" = true;
    if (p.loc == .mem) {
        const addr = readPtr(p);
        if (addr == 0) return self.fail(src, "@at of a null pointer", .{});
        if (self.allocOf(addr) != null)
            return .{ .T = pt, .loc = .{ .mem = @ptrFromInt(addr) } };
        if (cx == null) return self.fail(src, "@at of an address that isn't compile-time memory: what's there only exists when the program runs", .{});
    }
    // Once the address is materialized, it refers to the runtime copy.
    const rt = try self.rtType(pt);
    try self.checkRuntime(rt, src);
    const r = try self.materialize(cx, p, src);
    return regVal(cx.?, r, rt, true);
}

pub fn get(self: *State, cx: ?*Version, x: Val, idx: Val, at: ?SrcRef) Error!Val {
    const t = deref(x.T);
    if (t.raw == .ast or t.raw == .inlineast) {
        const a = try self.astOf(x, at);
        const k = try self.usizeOf(cx, idx, at);
        // past the end (an atom has no items): nothing
        if (a != .call or k >= a.call.len) return self.astVal(.{ .nil = State.srcOf(a) orelse (try self.synth(.id, "")).id });
        return self.astVal(a.call[k]);
    }
    const e = self.entry(t) orelse return self.fail(at, "@get takes an array or an ast, not a {f}", .{fmt.fmtT(self, t)});
    if (e != .arr) return self.fail(at, "@get takes an array or an ast, not a {f}", .{fmt.fmtT(self, t)});
    const es = try self.size(e.arr.elem);
    const et = try self.partOf(t, e.arr.elem);
    // a place in compile-time memory, at an index worked out while compiling
    if (x.loc == .mem and (cx == null or self.isCt(idx.T))) {
        const k = try self.usizeOf(cx, idx, at);
        if (e.arr.len == 0) {
            // unsized: as far as the memory it's in goes
            const base = @intFromPtr(x.loc.mem);
            const blk = self.allocOf(base) orelse return self.fail(at, "index {d} is past the end of a {f}", .{ k, fmt.fmtT(self, t) });
            if (base + (k + 1) * es > blk.base + blk.len)
                return self.fail(at, "index {d} is past the end of the memory a {f} is in", .{ k, fmt.fmtT(self, t) });
        } else if (k >= e.arr.len) return self.fail(at, "index {d} is past the end of a {f}", .{ k, fmt.fmtT(self, t) });
        return self.subVal(cx, x, k * es, et, at);
    }
    const ver = cx orelse return self.fail(at, "a runtime value can't be used while compiling", .{});
    if (self.isCt(et)) return self.fail(at, "compile-time items can't be indexed at runtime", .{});
    const p = try self.addrOf(cx, x, at);
    const pe = try self.castReg(ver, p, try self.ptrTo(et));
    // a compile-time index stays one: a view at it has a fixed offset
    var it = self.mk(.ulonglong);
    it = try self.withComptime(it, self.isCt(idx.T));
    const iv = try convert(self, cx, idx, it, at);
    const ir = try self.materialize(cx, iv, at);
    const d = try self.newReg(ver, try self.ptrTo(et));
    try self.emit(ver, .{ .math = .{ .op = cir.MathKind_add, .l = pe, .r = ir, .d = d } });
    const offset: ?i128 = if (self.isCt(idx.T)) readC(it, iv.loc.mem) *| @as(i128, es) else null;
    ver.body().addresses.define(d, ver.body().addresses.get(p).add(offset));
    var rt = et;
    rt.decorators.@"&" = x.T.decorators.@"&";
    return regVal(ver, d, rt, true);
}

pub fn memberOf(self: *State, cx: ?*Version, v: ?Val, m: Field, at: ?SrcRef) Error!Val {
    if (m.m.offset) |off| {
        if (v) |x| return self.subVal(cx, x, off, m.T, at);
        return self.fail(at, "field `{s}` requires a structure instance", .{m.m.name});
    }
    const namespace = self.constructors.get(m.owner).?.namespace;
    return namespace.ownVal(try self.symOf(m.m.name)).?;
}

pub fn dot(self: *State, cx: ?*Version, x: Val, name: []const u8, at: ?SrcRef) Error!Val {
    const t = deref(x.T);
    if (t.raw == .type and !self.isPtr(t)) {
        const tt = try self.typeOf(x, at);
        const m = (try self.member(tt, name)) orelse return self.fail(at, "{f} has no member {s}", .{ fmt.fmtT(self, tt), name });
        return memberOf(self, cx, null, m, at);
    }
    const m = (try self.member(t, name)) orelse return self.fail(at, "a {f} has no member {s}", .{ fmt.fmtT(self, t), name });
    return memberOf(self, cx, x, m, at);
}

/// Import definitions directly. Only an instance can supply fields.
pub fn using(self: *State, s: *Scope, cx: ?*Version, v: Val, at: ?SrcRef) Error!void {
    const by_type = deref(v.T).raw == .type and !self.isPtr(v.T);
    const t = if (by_type) try self.typeOf(v, at) else deref(v.T);
    if (self.constructors.get(t.raw)) |ctor| {
        if (!ctor.ready) return self.fail(at, "that struct is still being defined", .{});
    }
    const e = self.entry(t) orelse return self.fail(at, "@using takes a struct, not a {f}", .{fmt.fmtT(self, t)});
    if (e != .@"struct") return self.fail(at, "@using takes a struct, not a {f}", .{fmt.fmtT(self, t)});
    for (e.@"struct".members) |m| {
        // what a struct defines comes in, not runtime state: a file gives a
        // function that makes that, as an allocator is made
        if (m.offset != null and !self.isCt(m.type))
            return self.fail(at, "@using brings in what a struct defines, and `{s}` is a runtime field: give a function that makes it instead", .{m.name});
        const f = (try self.member(t, m.name)).?;
        try self.bind(s, m.name, try memberOf(self, cx, if (by_type) null else v, f, at), at);
    }
}

pub fn construct(self: *State, t: Type, at: ?SrcRef) Error!Val {
    if (t.decorators.@"&") return self.fail(at, "a reference can't be constructed", .{});
    if (t.raw == .any) return self.fail(at, "@any() can't be constructed", .{});
    return self.newMem(deref(t));
}

/// a value of its own, with the same contents
pub fn copy(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error!Val {
    const t = deref(v.T);
    switch (v.loc) {
        .mem => |m| {
            const n = try self.newMem(t);
            @memcpy(n.loc.mem[0..try self.size(t)], m[0..try self.size(t)]);
            return n;
        },
        .reg => {
            try self.use(cx, v, at);
            const ver = cx.?;
            const r = try self.materialize(cx, v, at);
            const d = try self.newReg(ver, t);
            ver.body().addresses.define(d, ver.body().addresses.get(r));
            try self.emit(ver, .{ .mov = .{ .kind = cir.MOV_VV, .l = r, .r = d, .size = try self.size(t) } });
            return regVal(ver, d, t, false);
        },
    }
}

/// v as t, differing only in qualifiers: a register's type is its own, so it's copied
pub fn retype(self: *State, cx: ?*Version, v: Val, t: Type, at: ?SrcRef) Error!Val {
    var c = if (v.loc == .mem) try value(self, cx, v, at) else try copy(self, cx, v, at);
    c.T = t;
    if (c.loc == .reg) c.loc.reg.ver.body().regs.items[c.loc.reg.r] = t;
    return c;
}

/// v as T
pub fn convert(self: *State, cx: ?*Version, v: Val, T: Type, at: ?SrcRef) Error!Val {
    const vt = deref(v.T);
    if (T.decorators.rest) return self.fail(at, "a @var() is only a function's last parameter", .{});
    if (T.raw == .any) {
        // @any() is a mask: the value keeps what it is, and what's on the
        // mask it has to have, outermost first
        const tl = self.levels(T);
        const vl = self.levels(vt);
        if (vl.len < tl.len) return self.fail(at, "a {f} doesn't match {f}", .{ fmt.fmtT(self, vt), fmt.fmtT(self, T) });
        for (tl, 0..) |l, k| if ((l.@"const" and !vl[k].@"const") or (l.@"volatile" and !vl[k].@"volatile"))
            return self.fail(at, "a {f} doesn't match {f}", .{ fmt.fmtT(self, vt), fmt.fmtT(self, T) });
        if (self.levels(T)[0].@"comptime" and !self.isCt(v.T))
            return self.fail(at, "a {f} isn't compile time", .{fmt.fmtT(self, vt)});
        if (T.decorators.@"&") return placeOf(self, cx, v, at);
        return value(self, cx, v, at);
    }
    // a reference to an ast takes the caller's ast, whatever it's typed
    if (T.decorators.@"&" and T.raw == .ast and self.levels(T).len == 1)
        return placeOf(self, cx, v, at);
    if (cx != null and self.isCt(T) and !self.isCt(vt))
        return self.fail(at, "a runtime value can't be compile time", .{});
    if (T.decorators.@"&") {
        if (!teq(try self.unq(vt), try self.unq(deref(T))))
            return self.fail(at, "a {f} can't be a {f}", .{ fmt.fmtT(self, vt), fmt.fmtT(self, T) });
        var r = try placeOf(self, cx, v, at);
        r.T = T;
        return r;
    }
    if (teq(vt, T)) return value(self, cx, v, at);
    const uv = try self.unq(vt);
    const ut = try self.unq(T);
    if (teq(uv, ut)) return retype(self, cx, v, T, at);
    // arrays whose items differ only in being compile time
    if (self.entry(uv)) |ea| if (self.entry(ut)) |eb| if (ea == .arr and eb == .arr and ea.arr.len == eb.arr.len) {
        var x = ea.arr.elem;
        var y = eb.arr.elem;
        x = try self.withComptime(x, false);
        y = try self.withComptime(y, false);
        if (teq(x, y)) return retype(self, cx, v, T, at);
    };
    const vint = uv.raw == .int and !self.isPtr(uv);
    if (vint and self.isCInt(ut)) {
        const x = if (State.smallIntVal(v)) |x| x else blk: {
            const b = State.rdInt(v);
            break :blk b.toInt(i128) catch return self.fail(at, "{f} doesn't fit in a {f}", .{ b, fmt.fmtT(self, T) });
        };
        if (!fitsC(ut, x)) {
            const b = State.rdInt(v);
            return self.fail(at, "{f} doesn't fit in a {f}", .{ b, fmt.fmtT(self, T) });
        }
        const r = try self.newMem(T);
        writeC(ut, r.loc.mem, x);
        return r;
    }
    if (vint and self.isFloat(ut)) {
        const x = if (State.smallIntVal(v)) |x| x else blk: {
            const b = State.rdInt(v);
            break :blk b.toInt(i128) catch return self.fail(at, "{f} doesn't fit in a {f}", .{ b, fmt.fmtT(self, T) });
        };
        const r = try self.newMem(T);
        State.writeF(ut, r.loc.mem, @floatFromInt(x));
        return r;
    }
    if (vint and (ut.raw == .bool and !self.isPtr(ut))) return self.fail(at, "an int isn't a bool", .{});
    if (self.isCInt(uv) and ut.raw == .int and !self.isPtr(ut)) {
        if (cx == null or self.isCt(v.T)) return self.intOf(readC(uv, v.loc.mem));
        return self.intVal(try self.bigOf(cx, v, at));
    }
    // floats and C's numbers: each to each, as C converts them
    if ((self.isFloat(uv) and (self.isFloat(ut) or self.isCInt(ut) or (ut.raw == .bool and !self.isPtr(ut)))) or
        (self.isFloat(ut) and (self.isCInt(uv) or (uv.raw == .bool and !self.isPtr(uv)))))
    {
        if (cx == null or self.isCt(v.T)) {
            const r = try self.newMem(T);
            if (self.isFloat(uv)) {
                const x = State.readF(uv, v.loc.mem);
                if (self.isFloat(ut)) {
                    State.writeF(ut, r.loc.mem, x);
                } else if (ut.raw == .bool) {
                    r.loc.mem[0] = @intFromBool(x != 0);
                } else {
                    // as C does: toward zero, and it has to fit
                    if (std.math.isNan(x) or @abs(x) >= 0x1p127) return self.fail(at, "{d} doesn't fit in a {f}", .{ x, fmt.fmtT(self, T) });
                    const n: i128 = @intFromFloat(@trunc(x));
                    if (!fitsC(ut, n)) return self.fail(at, "{d} doesn't fit in a {f}", .{ x, fmt.fmtT(self, T) });
                    writeC(ut, r.loc.mem, n);
                }
            } else State.writeF(ut, r.loc.mem, @floatFromInt(readC(uv, v.loc.mem)));
            return r;
        }
        const l = try self.materialize(cx, v, at);
        const ver = cx.?;
        return regVal(ver, try self.castReg(ver, l, T), T, false);
    }
    const boolV = uv.raw == .bool and !self.isPtr(uv);
    const boolT = ut.raw == .bool and !self.isPtr(ut);
    const scalarV = self.isCInt(uv) or self.isPtr(uv) or boolV;
    const scalarT = self.isCInt(ut) or self.isPtr(ut) or boolT;
    if (scalarV and scalarT and !(boolV and self.isPtr(ut)) and !(boolT and self.isPtr(uv))) {
        if (cx == null or self.isCt(v.T)) {
            const r = try self.newMem(T);
            const x: i128 = if (self.isPtr(uv)) @intCast(readPtr(v)) else readC(uv, v.loc.mem);
            if (self.isPtr(ut)) {
                @as(*align(1) usize, @ptrCast(r.loc.mem)).* = @truncate(@as(u128, @bitCast(x)));
            } else if (ut.raw == .bool) r.loc.mem[0] = @intFromBool(x != 0) else writeC(ut, r.loc.mem, x);
            return r;
        }
        const l = try self.materialize(cx, v, at);
        const ver = cx.?;
        return regVal(ver, try self.castReg(ver, l, T), T, false);
    }
    if (uv.raw == .Fn and !self.isPtr(uv)) if (self.entry(ut)) |e| if (e == .fnptr)
        return self.fail(at, "converting a function to a @fnptr happens at runtime: not supported yet", .{});
    return self.fail(at, "a {f} can't be converted to a {f}", .{ fmt.fmtT(self, vt), fmt.fmtT(self, T) });
}

pub fn assign(self: *State, cx: ?*Version, dest: Val, src: Val, at: ?SrcRef) Error!Val {
    const dt = deref(dest.T);
    if (self.levels(dt)[0].@"const") return self.fail(at, "a const can't be assigned", .{});
    // storage made while compiling is written while compiling: from runtime
    // code only compile-time typed storage is, by compile-time code in it.
    // whatever the value happens to be
    if (dest.loc == .mem and cx != null and !self.isCt(dt))
        return self.fail(at, "runtime code can't write storage made while compiling: make the storage at runtime (let in a function)", .{});
    const s = try convert(self, cx, src, dt, at);
    const n = try self.size(dt);
    switch (dest.loc) {
        .mem => |m| {
            @memcpy(m[0..n], s.loc.mem[0..n]);
        },
        .reg => |r| {
            try self.use(cx, dest, at);
            const l = try self.materialize(cx, s, at);
            const space = &r.ver.body().addresses;
            try space.store(self.a, r.r, r.ind);
            try self.emit(r.ver, .{ .mov = .{ .kind = if (r.ind) cir.MOV_VP else cir.MOV_VV, .l = l, .r = r.r, .size = n } });
        },
    }
    return dest;
}

pub fn smallBin(self: *State, b: B, xi: i128, yi: i128, at: ?SrcRef) Error!?Val {
    switch (b) {
        .@"<=>" => return try self.intOf(@as(i8, if (xi < yi) -1 else if (xi > yi) 1 else 0)),
        .@"==", .@"!=", .@"<", .@">", .@"<=", .@">=" => return try self.boolVal(switch (b) {
            .@"==" => xi == yi,
            .@"!=" => xi != yi,
            .@"<" => xi < yi,
            .@">" => xi > yi,
            .@"<=" => xi <= yi,
            .@">=" => xi >= yi,
            else => unreachable,
        }),
        .@"+" => return try self.intOf(xi + yi),
        .@"-" => return try self.intOf(xi - yi),
        .@"*" => if (xi >= std.math.minInt(i64) and xi <= std.math.maxInt(i64) and
            yi >= std.math.minInt(i64) and yi <= std.math.maxInt(i64))
            return try self.intOf(xi * yi),
        .@"/" => {
            if (yi == 0) return self.fail(at, "division by zero", .{});
            return try self.intOf(@divTrunc(xi, yi));
        },
        .@"%" => {
            if (yi == 0) return self.fail(at, "division by zero", .{});
            return try self.intOf(@rem(xi, yi));
        },
        .band, .bor, .bxor => if (xi >= 0 and yi >= 0) {
            const z: i128 = switch (b) {
                .band => xi & yi,
                .bor => xi | yi,
                .bxor => xi ^ yi,
                else => unreachable,
            };
            return try self.intOf(z);
        },
        .shl, .shr => if (xi >= 0 and yi >= 0 and yi <= 63) {
            const sh: u7 = @intCast(yi);
            return try self.intOf(if (b == .shl) xi << sh else xi >> sh);
        },
        else => {},
    }
    return null;
}

pub fn bigBin(self: *State, b: B, x: BigConst, y: BigConst, at: ?SrcRef) Error!Val {
    if (b == .@"<=>") return self.intOf(@as(i8, switch (x.order(y)) {
        .lt => -1,
        .eq => 0,
        .gt => 1,
    }));
    if (isCmp(b)) {
        const o = x.order(y);
        return self.boolVal(switch (b) {
            .@"==" => o == .eq,
            .@"!=" => o != .eq,
            .@"<" => o == .lt,
            .@">" => o == .gt,
            .@"<=" => o != .gt,
            .@">=" => o != .lt,
            else => unreachable,
        });
    }
    var mx = try BigM.init(self.a);
    try mx.copy(x);
    var my = try BigM.init(self.a);
    try my.copy(y);
    var r = try BigM.init(self.a);
    switch (b) {
        .@"+" => try r.add(&mx, &my),
        .@"-" => try r.sub(&mx, &my),
        .@"*" => try r.mul(&mx, &my),
        .@"/", .@"%" => {
            if (y.eqlZero()) return self.fail(at, "division by zero", .{});
            var q = try BigM.init(self.a);
            try q.divTrunc(&r, &mx, &my);
            if (b == .@"/") return self.intVal(q.toConst());
        },
        .band => try r.bitAnd(&mx, &my),
        .bor => try r.bitOr(&mx, &my),
        .bxor => try r.bitXor(&mx, &my),
        .shl, .shr => {
            const n = y.toInt(usize) catch return self.fail(at, "shift by {f}", .{y});
            if (b == .shl) try r.shiftLeft(&mx, n) else try r.shiftRight(&mx, n);
        },
        else => return self.fail(at, "{s} doesn't apply to integers", .{@tagName(b)}),
    }
    return self.intVal(r.toConst());
}

pub fn mathKind(b: B) cir.mathKind {
    return switch (b) {
        .@"+" => cir.MathKind_add,
        .@"-" => cir.MathKind_sub,
        .@"*" => cir.MathKind_mul,
        .@"/" => cir.MathKind_div,
        .@"%" => cir.MathKind_mod,
        .band => cir.MathKind_band,
        .bor => cir.MathKind_bor,
        .bxor => cir.MathKind_bxor,
        .shl => cir.MathKind_shl,
        .shr => cir.MathKind_shr,
        .@"==" => cir.MathKind_eq,
        .@"!=" => cir.MathKind_ne,
        .@"<" => cir.MathKind_lt,
        .@">" => cir.MathKind_gt,
        .@"<=" => cir.MathKind_le,
        .@">=" => cir.MathKind_ge,
        .@"and" => cir.MathKind_and,
        .@"or" => cir.MathKind_or,
        .xor => cir.MathKind_xor,
        .@"<=>" => cir.MathKind_cmp,
        else => unreachable,
    };
}

pub fn isCmp(b: B) bool {
    return switch (b) {
        .@"==", .@"!=", .@"<", .@">", .@"<=", .@">=" => true,
        else => false,
    };
}

pub fn cMath(b: B, t: Type, x: i128, y: i128) ?i128 {
    const signed = isSigned(t);
    _ = signed;
    return switch (b) {
        .@"+" => x +% y,
        .@"-" => x -% y,
        .@"*" => x *% y,
        .@"/" => if (y == 0) null else @divTrunc(x, y),
        .@"%" => if (y == 0) null else @rem(x, y),
        .band => x & y,
        .bor => x | y,
        .bxor => x ^ y,
        .shl => if (y < 0 or y > 127) null else x << @intCast(y),
        .shr => if (y < 0 or y > 127) null else x >> @intCast(y),
        .@"==" => @intFromBool(x == y),
        .@"!=" => @intFromBool(x != y),
        .@"<" => @intFromBool(x < y),
        .@">" => @intFromBool(x > y),
        .@"<=" => @intFromBool(x <= y),
        .@">=" => @intFromBool(x >= y),
        .@"<=>" => @as(i128, @intFromBool(x > y)) - @intFromBool(x < y),
        .@"and" => @intFromBool(x != 0 and y != 0),
        .@"or" => @intFromBool(x != 0 or y != 0),
        .xor => @intFromBool((x != 0) != (y != 0)),
        else => null,
    };
}

fn scalarResult(self: *State, b: B, tx: Type, ty: Type, now_both: bool, at: ?SrcRef) Error!Type {
    const floats = self.isFloat(tx) and self.isFloat(ty);
    const isBool = tx.raw == .bool and !self.isPtr(tx) and ty.raw == .bool and !self.isPtr(ty);
    const logic = b == .@"and" or b == .@"or" or b == .xor;
    if (logic and !isBool) return self.fail(at, "{s} takes bools, not a {f} and a {f}", .{ @tagName(b), fmt.fmtT(self, tx), fmt.fmtT(self, ty) });
    if (isBool and !logic and b != .@"==" and b != .@"!=") return self.fail(at, "bools don't {s}", .{@tagName(b)});
    var rt: Type = tx;
    if (self.isPtr(tx) and self.isCInt(ty) and (b == .@"+" or b == .@"-")) {
        rt = tx;
    } else if (self.isCInt(tx) or self.isFloat(tx) or self.isPtr(tx) or isBool) {
        if (!teq(tx, ty)) return self.fail(at, "a {f} and a {f} don't mix: convert one", .{ fmt.fmtT(self, tx), fmt.fmtT(self, ty) });
        if (floats) switch (b) {
            .@"%", .band, .bor, .bxor, .shl, .shr => return self.fail(at, "{s} doesn't apply to a {f}", .{ @tagName(b), fmt.fmtT(self, tx) }),
            else => {},
        };
    } else return self.fail(at, "{s} doesn't apply to a {f}{s}", .{ @tagName(b), fmt.fmtT(self, tx), if (now_both) "" else ": only scalars compare there" });
    if (isCmp(b) or logic) rt = self.mk(.bool);
    if (b == .@"<=>") rt = self.mk(.sint);
    return rt;
}

// Check a lowered operator without reading either operand or performing
// value-dependent checks such as division by zero.
pub fn binaryType(self: *State, b: B, left: Type, right: Type, at: ?SrcRef) Error!Type {
    var tx = try self.unq(left);
    var ty = try self.unq(right);
    const xint = tx.raw == .int and !self.isPtr(tx);
    const yint = ty.raw == .int and !self.isPtr(ty);
    if (xint and yint) return if (isCmp(b)) self.mk(.bool) else tx;
    if (b == .@"==" or b == .@"!=") return self.mk(.bool);
    if (xint and (self.isCInt(ty) or self.isFloat(ty) or self.isPtr(ty) or ty.raw == .bool))
        tx = if (self.isPtr(ty)) self.mk(.slonglong) else ty;
    if (yint and (self.isCInt(tx) or self.isFloat(tx) or self.isPtr(tx) or tx.raw == .bool))
        ty = if (self.isPtr(tx)) self.mk(.slonglong) else tx;
    return scalarResult(self, b, tx, ty, true, at);
}

pub fn binop(self: *State, cx: ?*Version, b: B, a0: Val, b0: Val, at: ?SrcRef) Error!Val {
    var x = a0;
    var y = b0;
    // two compile-time values make one: the result is as compile time as
    // what it's made of
    const ct = self.isCt(a0.T) and self.isCt(b0.T);
    var tx = try self.unq(x.T);
    var ty = try self.unq(y.T);
    const xint = tx.raw == .int and !self.isPtr(tx);
    const yint = ty.raw == .int and !self.isPtr(ty);
    if (xint and yint) {
        if (State.smallIntVal(x)) |xi| if (State.smallIntVal(y)) |yi|
            if (try smallBin(self, b, xi, yi, at)) |r| return ctIf(self, r, r.T.raw == .bool);
        const r = try bigBin(self, b, try self.bigOf(cx, x, at), try self.bigOf(cx, y, at), at);
        return ctIf(self, r, r.T.raw == .bool);
    }
    // an int meets a C value: it becomes one
    if (xint and (self.isCInt(ty) or self.isFloat(ty) or self.isPtr(ty) or ty.raw == .bool)) {
        const to = if (self.isPtr(ty)) self.mk(.slonglong) else ty;
        x = try convert(self, cx, x, to, at);
        tx = to;
    }
    if (yint and (self.isCInt(tx) or self.isFloat(tx) or self.isPtr(tx) or tx.raw == .bool)) {
        const to = if (self.isPtr(tx)) self.mk(.slonglong) else tx;
        y = try convert(self, cx, y, to, at);
        ty = to;
    }
    // done now when it's compile time: compile-time values, or code running
    // while compiling. two runtime values in runtime code are runtime code,
    // whatever is known about them
    const now = ct or cx == null;
    const now_both = now;
    // values that only exist while compiling compare by content
    const floats = self.isFloat(tx) and self.isFloat(ty);
    if (now_both and (b == .@"==" or b == .@"!=") and !floats and (self.isCt(tx) or !(self.isCInt(tx) or self.isPtr(tx) or tx.raw == .bool) or !teq(tx, ty))) {
        if (!teq(tx, ty) and !(tx.raw == ty.raw and tx.raw.get_comptime() != null)) {
            if ((self.isCInt(tx) or self.isFloat(tx)) and (self.isCInt(ty) or self.isFloat(ty))) return self.fail(at, "a {f} and a {f} don't compare: convert one", .{ fmt.fmtT(self, tx), fmt.fmtT(self, ty) });
            return ctIf(self, try self.boolVal(b == .@"!="), ct);
        }
        const eq = try eqlVal(self, x, y, tx);
        return ctIf(self, try self.boolVal(if (b == .@"==") eq else !eq), ct);
    }
    var rt = try scalarResult(self, b, tx, ty, now_both, at);
    if (ct) rt = try self.withComptime(rt, true);
    if (now_both) {
        const r = try self.newMem(rt);
        if (self.isPtr(tx)) {
            const px: i128 = @intCast(readPtr(x));
            if (self.isPtr(ty)) {
                const py: i128 = @intCast(readPtr(y));
                const z = cMath(b, self.mk(.ulonglong), px, py) orelse return self.fail(at, "{s} doesn't apply to pointers", .{@tagName(b)});
                if (rt.raw == .bool and !self.isPtr(rt)) r.loc.mem[0] = @intCast(z) else writeC(rt, r.loc.mem, z);
                return r;
            }
            const step: i128 = @intCast(try self.size(try self.pointee(tx)));
            const off = readC(ty, y.loc.mem) * step;
            const z = if (b == .@"+") px + off else px - off;
            @as(*align(1) usize, @ptrCast(r.loc.mem)).* = @intCast(z);
            return r;
        }
        if (floats) {
            fMath(b, tx, x.loc.mem, y.loc.mem, rt, r.loc.mem);
            return r;
        }
        const z = cMath(b, tx, readC(tx, x.loc.mem), readC(ty, y.loc.mem)) orelse return self.fail(at, "division by zero", .{});
        writeC(rt, r.loc.mem, z);
        return r;
    }
    const ver = cx orelse return self.fail(at, "a runtime value can't be used while compiling", .{});
    const l = try self.materialize(cx, x, at);
    const r = try self.materialize(cx, y, at);
    const d = try self.newReg(ver, rt);
    const base = ver.body().addresses.get(l);
    if (base.origin != .unknown and self.isCInt(ty) and (b == .@"+" or b == .@"-")) {
        var offset: ?i128 = null;
        if (self.isCt(b0.T) and y.loc == .mem) {
            const step: i128 = if (self.isPtr(tx)) @intCast(try self.size(try self.pointee(tx))) else 1;
            const bytes = readC(ty, y.loc.mem) *| step;
            offset = if (b == .@"+") bytes else 0 -| bytes;
        }
        ver.body().addresses.define(d, base.add(offset));
    }
    try self.emit(ver, .{ .math = .{ .op = mathKind(b), .l = l, .r = r, .d = d } });
    return regVal(ver, d, rt, false);
}

/// x b y, floats of type t, worked out in t's own precision, as C does
fn fMath(b: B, t: Type, xp: [*]const u8, yp: [*]const u8, rt: Type, out: [*]u8) void {
    switch (t.raw) {
        inline .float, .lfloat => |k| {
            const F = if (k == .float) f32 else f64;
            const x = @as(*align(1) const F, @ptrCast(xp)).*;
            const y = @as(*align(1) const F, @ptrCast(yp)).*;
            const z: F = switch (b) {
                .@"+" => x + y,
                .@"-" => x - y,
                .@"*" => x * y,
                .@"/" => x / y,
                else => {
                    if (b == .@"<=>") {
                        writeC(rt, out, @as(i128, @intFromBool(x > y)) - @intFromBool(x < y));
                        return;
                    }
                    out[0] = @intFromBool(switch (b) {
                        .@"==" => x == y,
                        .@"!=" => x != y,
                        .@"<" => x < y,
                        .@">" => x > y,
                        .@"<=" => x <= y,
                        .@">=" => x >= y,
                        else => unreachable,
                    });
                    return;
                },
            };
            @as(*align(1) F, @ptrCast(out)).* = z;
        },
        else => unreachable,
    }
}

fn ctIf(self: *State, v: Val, ct: bool) Error!Val {
    var r = v;
    if (ct) r.T = try self.withComptime(r.T, true);
    return r;
}

pub fn eqlVal(self: *State, x: Val, y: Val, t: Type) Error!bool {
    if (self.isPtr(t)) return readPtr(x) == readPtr(y);
    return switch (t.raw) {
        .int => blk: {
            if (State.smallIntVal(x)) |xi| if (State.smallIntVal(y)) |yi| break :blk xi == yi;
            break :blk State.rdInt(x).eql(State.rdInt(y));
        },
        .ast, .inlineast => eqlAst(self, rd(Ast, x).*, rd(Ast, y).*),
        .type => teq(rd(Type, x).*, rd(Type, y).*),
        .builtin => rd(B, x).* == rd(B, y).*,
        .Fn => rd(u32, x).* == rd(u32, y).*,
        .void => true,
        else => blk: {
            if (self.entry(t)) |e| if (e == .@"struct") {
                for (e.@"struct".members) |m| {
                    const off = m.offset orelse continue;
                    const fx = Val{ .T = m.type, .loc = .{ .mem = x.loc.mem + off } };
                    const fy = Val{ .T = m.type, .loc = .{ .mem = y.loc.mem + off } };
                    if (!try eqlVal(self, fx, fy, try self.unq(m.type))) break :blk false;
                }
                break :blk true;
            };
            const n = try self.size(t);
            break :blk std.mem.eql(u8, x.loc.mem[0..n], y.loc.mem[0..n]);
        },
    };
}

pub fn eqlAst(self: *State, x: Ast, y: Ast) Error!bool {
    if (std.meta.activeTag(x) != std.meta.activeTag(y)) return false;
    return switch (x) {
        .val => |v| State.teq(v.ty, y.val.ty) and
            (v.data == y.val.data or (!v.ty.decorators.@"&" and try eqlVal(self, v.value(), y.val.value(), v.ty))),
        .nil => true,
        .id => |r| std.mem.eql(u8, r.gets(), y.id.gets()),
        .call => |items| items.len == y.call.len and for (items, y.call) |p, q| {
            if (!try eqlAst(self, p, q)) break false;
        } else true,
    };
}
