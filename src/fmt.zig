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
    /// structs around this one: a struct inside another is shown only so deep,
    /// since one can point to itself
    depth: u8 = 0,
    fn sub(x: TFmt, t: Type) TFmt {
        return .{ .s = x.s, .t = t, .depth = x.depth + 1 };
    }
    pub fn format(x: TFmt, w: *std.Io.Writer) std.Io.Writer.Error!void {
        const s = x.s;
        const t = x.t;
        const lv = s.levels(t);
        if (t.decorators.rest) try w.writeAll("..");
        if (t.decorators.@"&") try w.writeAll("&");
        for (lv[0 .. lv.len - 1]) |l| {
            if (l.@"comptime") try w.writeAll("comptime ");
            if (l.@"const") try w.writeAll("const ");
            if (l.@"volatile") try w.writeAll("volatile ");
            try w.writeAll(if (l.@"*" == .restrict) "*restrict " else "*");
        }
        const base = lv[lv.len - 1];
        if (base.@"comptime") try w.writeAll("comptime ");
        if (base.@"const") try w.writeAll("const ");
        if (base.@"volatile") try w.writeAll("volatile ");
        if (isUser(t.raw)) switch (s.types.get(t.raw)) {
            .arr => |a| try w.print("[{d}]{f}", .{ a.len, x.sub(a.elem) }),
            .fnptr => |ts| {
                try w.writeAll("fn(");
                for (ts[0 .. ts.len - 1], 0..) |p, k| try w.print("{s}{f}", .{ if (k == 0) "" else ", ", x.sub(p) });
                try w.print(") {f}", .{x.sub(ts[ts.len - 1])});
            },
            .coroutine => try w.writeAll("coroutine"),
            .@"opaque" => |n| try w.writeAll(n),
            .@"struct" => |ms| try structText(x, t.raw, ms.members, w),
        } else try w.writeAll(shortName(t.raw));
    }
};

/// a built in type as the library's short name for it
fn shortName(t: TypeIdx) []const u8 {
    return switch (t) {
        .ulonglong => "ull",
        .ulong => "ul",
        .uint => "ui",
        .ushort => "us",
        .uchar => "uc",
        .slonglong => "ill",
        .slong => "il",
        .sint => "ii",
        .sshort => "is",
        .schar => "ic",
        .inlineast => "inline",
        else => @tagName(t),
    };
}

/// its fields, each named and typed; one still being made, what's making
/// it; one with no fields, where it was written
fn structText(x: TFmt, t: TypeIdx, ms: []const types.TypeMap.StructMember, w: *std.Io.Writer) std.Io.Writer.Error!void {
    const s = x.s;
    if (s.pending.get(t)) |ver| {
        const name = if (ver.func) |func| s.fn_names.get(func.id) orelse "<function>" else "<function>";
        return w.print("the result of {s}", .{name});
    }
    var fields: usize = 0;
    for (ms) |m| fields += @intFromBool(m.offset != null);
    if (fields == 0) {
        if (s.struct_at.get(t)) |at| switch (at.src.*) {
            .disk => |d| {
                const line = std.mem.count(u8, d.content[0..at.off], "\n") + 1;
                return w.print("struct{{}} at {s}:{d}", .{ d.filename, line });
            },
            else => {},
        };
        return w.writeAll("struct{}");
    }
    if (x.depth >= 2) return w.writeAll("struct{..}");
    try w.writeAll("struct{");
    var first = true;
    for (ms) |m| {
        if (m.offset == null) continue;
        try w.print("{s}{s}: {f}", .{ if (first) "" else ", ", m.name, x.sub(m.type) });
        first = false;
    }
    return w.writeAll("}");
}

/// where text[start..end] ends once the brackets it opens are closed: the
/// leaves of a call stop at its last name, before the brackets around it
pub fn closeBrackets(text: []const u8, start: u32, end: u32) u32 {
    var depth: u32 = 0;
    var i: u32 = start;
    while (i < text.len) : (i += 1) {
        if (i >= end and depth == 0) return i;
        switch (text[i]) {
            '(', '[', '{' => depth += 1,
            ')', ']', '}' => if (depth > 0) {
                depth -= 1;
            } else if (i >= end) return i,
            '"' => {
                i += 1;
                while (i < text.len and text[i] != '"' and text[i] != '\n') : (i += 1) {
                    if (text[i] == '\\') i += 1;
                }
            },
            else => {},
        }
    }
    return @intCast(text.len);
}

/// node's text, where its first leaf's file has it
fn nodeText(node: Ast) ?[]const u8 {
    const first = State.srcOf(node) orelse return null;
    var lo: u32 = first.off;
    var hi: u32 = first.off + first.len;
    leafSpan(node, first.src, &lo, &hi);
    const text = first.src.bytes();
    return text[lo..closeBrackets(text, lo, hi)];
}
fn leafSpan(node: Ast, src: *const astm.FileItem, lo: *u32, hi: *u32) void {
    switch (node) {
        .nil, .val, .id => if (State.srcOf(node)) |x| {
            if (x.src != src) return;
            lo.* = @min(lo.*, x.off);
            hi.* = @max(hi.*, x.off + x.len);
        },
        .call => |items| for (items) |it| leafSpan(it, src, lo, hi),
    }
}

/// a function as it was written: fn [its parameters] its result
fn fnText(s: *State, id: u32, w: *std.Io.Writer) std.Io.Writer.Error!void {
    const func = for (s.functions.items) |f| {
        if (f.id == id) break f;
    } else return w.print("<function {d}>", .{id});
    try w.writeAll(if (func.constructor != null) "structure [" else "fn [");
    for (func.params, 0..) |p, k| try w.print("{s}{s}", .{ if (k == 0) "" else ", ", nodeText(p) orelse "?" });
    const ret = func.ret orelse return w.writeByte(']');
    return w.print("] {s}", .{nodeText(ret) orelse "?"});
}

/// whether bytes are text: printable, then maybe zeros. anything else in
/// chars (a buffer, bits) is numbers, and a zero mid-text would end the line
/// an editor shows
fn isText(bytes: []const u8) bool {
    const text = std.mem.trimEnd(u8, bytes, "\x00");
    if (text.len == 0) return bytes.len == 0;
    for (text) |c| if (!(std.ascii.isPrint(c) or c == '\n' or c == '\r' or c == '\t')) return false;
    return true;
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
            .ast, .inlineast => return w.print("'{f}", .{rd(Ast, v).fmt(s)}),
            .void => return w.writeAll("void"),
            .Fn => return fnText(s, rd(u32, v).*, w),
            .builtin => return w.print("@{s}", .{@tagName(rd(B, v).*)}),
            else => {},
        }
        if (s.entry(t)) |e| switch (e) {
            .arr => |a| if ((a.elem.raw == .uchar or a.elem.raw == .schar) and isText(v.loc.mem[0..a.len])) {
                const bytes = v.loc.mem[0..a.len];
                const text = std.mem.trimEnd(u8, bytes, "\x00");
                try w.writeByte('"');
                for (text) |c| switch (c) {
                    '"' => try w.writeAll("\\\""),
                    '\\' => try w.writeAll("\\\\"),
                    '\n' => try w.writeAll("\\n"),
                    '\r' => try w.writeAll("\\r"),
                    '\t' => try w.writeAll("\\t"),
                    else => try w.writeByte(c),
                };
                // the zeros after it: C's end of a string
                for (0..bytes.len - text.len) |_| try w.writeAll("\\0");
                return w.writeByte('"');
            } else {
                try w.writeAll("[");
                const es = s.size(a.elem) catch 0;
                for (0..a.len) |k| try w.print("{s}{f}", .{ if (k == 0) "" else ", ", fmtV(s, .{ .T = a.elem, .loc = .{ .mem = v.loc.mem + k * es } }) });
                return w.writeAll("]");
            },
            .@"struct" => |ms| {
                try w.writeAll("{");
                var first = true;
                for (ms.members) |m| {
                    const off = m.offset orelse continue;
                    const fv: Val = .{ .T = m.type, .loc = .{ .mem = v.loc.mem + off } };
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
