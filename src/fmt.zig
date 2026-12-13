//! Types and values as text.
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
const find = State.find;
const teq = State.teq;
const builtinNamed = State.builtinNamed;
const Field = State.Field;
const CallSt = lower.CallSt;
const ApplySt = lower.ApplySt;
const QuoteSt = lower.QuoteSt;
const BargsSt = lower.BargsSt;
const FileSt = lower.FileSt;
const MethodSt = lower.MethodSt;

pub fn fmtT(self: *State, t: Type) TFmt {
    return .{ .s = self, .t = t };
}

pub const TFmt = struct {
    s: *State,
    t: Type,
    pub fn format(x: TFmt, w: *std.Io.Writer) std.Io.Writer.Error!void {
        const s = x.s;
        const t = x.t;
        const lv = s.levels(t);
        if (t.decorators.rest) try w.writeAll("@var(");
        if (t.decorators.@"&") try w.writeAll("@refT(");
        if (t.decorators.@"comptime") try w.writeAll("@comptime(");
        for (lv[0 .. lv.len - 1]) |l| {
            if (l.@"const") try w.writeAll("@const(");
            if (l.@"volatile") try w.writeAll("@volatile(");
            try w.writeAll(if (l.@"*" == .restrict) "@restrict(@ptr(" else "@ptr(");
        }
        const base = lv[lv.len - 1];
        if (base.@"const") try w.writeAll("@const(");
        if (base.@"volatile") try w.writeAll("@volatile(");
        if (isUser(t.raw)) switch (s.types.get(t.raw)) {
            .arr => |a| try w.print("@arr[{d}, {f}]", .{ a.len, fmtT(s, a.elem) }),
            .fnptr => |ts| {
                try w.writeAll("@fnptr[[");
                for (ts[0 .. ts.len - 1], 0..) |p, k| try w.print("{s}{f}", .{ if (k == 0) "" else ", ", fmtT(s, p) });
                try w.print("], {f}]", .{fmtT(s, ts[ts.len - 1])});
            },
            .@"opaque" => |n| try w.print("@opaqueType(\"{s}\")", .{n}),
            .@"struct" => try structName(s, t.raw, w),
        } else try w.print("@{s}()", .{@tagName(t.raw)});
        if (base.@"volatile") try w.writeAll(")");
        if (base.@"const") try w.writeAll(")");
        for (lv[0 .. lv.len - 1]) |l| {
            try w.writeAll(if (l.@"*" == .restrict) "))" else ")");
            if (l.@"volatile") try w.writeAll(")");
            if (l.@"const") try w.writeAll(")");
        }
        if (t.decorators.@"comptime") try w.writeAll(")");
        if (t.decorators.@"&") try w.writeAll(")");
        if (t.decorators.rest) try w.writeAll(")");
    }
};

/// what made it and with what, else the name it was first bound to, else
/// where it was written
fn structName(s: *State, t: TypeIdx, w: *std.Io.Writer) std.Io.Writer.Error!void {
    if (s.pending.get(t)) |ver| {
        const name = if (ver.func) |func| s.fn_names.get(func.id) orelse "<function>" else "<function>";
        return w.print("the result of {s}", .{name});
    }
    if (s.wherefrom.get(t)) |id| for (s.functions.items) |func| {
        if (func.id != id) continue;
        var it = func.cache.valueIterator();
        while (it.next()) |c| {
            if (c.val.T.raw != .type or c.val.loc != .mem or rd(Type, c.val).raw != t) continue;
            try w.writeAll(s.fn_names.get(id) orelse "<function>");
            try w.writeAll("(");
            for (c.args, 0..) |x, k| try w.print("{s}{f}", .{ if (k == 0) "" else ", ", fmtV(s, x) });
            return w.writeAll(")");
        }
    };
    if (s.type_names.get(t)) |n| return w.writeAll(n);
    if (s.struct_at.get(t)) |at| switch (at.src.*) {
        .disk => |d| {
            const line = std.mem.count(u8, d.content[0..at.off], "\n") + 1;
            return w.print("@struct at {s}:{d}", .{ d.filename, line });
        },
        else => {},
    };
    return w.print("@struct#{d}", .{@intFromEnum(t)});
}

pub fn fmtV(self: *State, v: Val) VFmt {
    return .{ .s = self, .v = v };
}

pub const VFmt = struct {
    s: *State,
    v: Val,
    pub fn format(x: VFmt, w: *std.Io.Writer) std.Io.Writer.Error!void {
        const s = x.s;
        const v = x.v;
        const t = deref(v.T);
        if (v.loc == .reg) return w.print("<runtime {f}>", .{fmtT(s, t)});
        if (s.isPtr(t)) return w.print("0x{x}", .{readPtr(v)});
        if (s.isCInt(t)) return w.print("{d}", .{readC(t, v.loc.mem)});
        if (s.isFloat(t)) return w.print("{d}", .{State.readF(t, v.loc.mem)});
        switch (t.raw) {
            .bool => return w.writeAll(if (v.loc.mem[0] != 0) "true" else "false"),
            .int => return w.print("{f}", .{State.rdInt(v)}),
            .type => return w.print("{f}", .{fmtT(s, rd(Type, v).*)}),
            .ast, .inlineast => return w.print("'{f}", .{rd(Ast, v).*}),
            .void => return w.writeAll("void"),
            .Fn => return w.print("<function {d}>", .{rd(u32, v).*}),
            .builtin => return w.print("@{s}", .{@tagName(rd(B, v).*)}),
            else => {},
        }
        if (s.entry(t)) |e| switch (e) {
            .arr => |a| if (a.elem.raw == .uchar or a.elem.raw == .schar) {
                return w.print("\"{s}\"", .{v.loc.mem[0..a.len]});
            } else {
                try w.writeAll("[");
                const es = s.size(a.elem) catch 0;
                for (0..a.len) |k| try w.print("{s}{f}", .{ if (k == 0) "" else ", ", fmtV(s, .{ .T = a.elem, .loc = .{ .mem = v.loc.mem + k * es } }) });
                return w.writeAll("]");
            },
            .@"struct" => |ms| {
                try w.writeAll("{");
                var first = true;
                for (ms) |m| {
                    if (!m.field) continue;
                    const f = (s.member(t, m.name) catch return) orelse continue;
                    const fv: Val = .{ .T = m.type, .loc = .{ .mem = v.loc.mem + f.off } };
                    try w.print("{s}{s} = {f}", .{ if (first) " " else ", ", m.name, fmtV(s, fv) });
                    first = false;
                }
                return w.writeAll(" }");
            },
            else => {},
        };
        return w.print("<{f}>", .{fmtT(s, t)});
    }
};
