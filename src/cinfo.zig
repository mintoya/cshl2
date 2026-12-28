//! What C declares. `zig cc -E` expands the program's @cincludes, with the
//! same headers and defines as the C output is compiled with; Aro, the C
//! frontend that comes with zig, parses that in-process. Done when first
//! needed, and again when the list of includes grows.
//!
//! C's types are the compiler's: ints are themselves, pointers, arrays and
//! function pointers are made of what they hold, and a struct, union or
//! anything else with a name in C is @opaqueType of that name, so the C
//! output says `struct stat` and it is C's own. What an opaque type is made
//! of (its size, alignment and members) is C's, asked for here when the
//! compiler needs it, whoever wrote the @opaqueType.
const std = @import("std");
const options = @import("options");
/// only when built with C types: Aro and zig's API move
const aro = if (options.c_types) @import("aro") else struct {};
const lower = @import("lower.zig");
const deps = @import("deps.zig");
const types = @import("types.zig");
const fmt = @import("fmt.zig");
const SrcRef = @import("ast.zig").SrcRef;
const State = lower.State;
const Error = lower.Error;
const QualType = aro.QualType;
const Type = types.Type;

/// what the @cincludes are preprocessed with: the flags the C output is
/// compiled with (see main), and the macros kept, so what's asked of C can
/// use them
const pp_flags = [_][]const u8{ "-std=gnu11", "-w", "-E", "-P", "-dD" };

/// a member of an opaque type, as C has it
const Raw = struct { name: []const u8, off: usize, qt: QualType };

pub const CInfo = if (options.c_types) AroInfo else NoInfo;

/// what the C output starts with (see cgen), then the @cincludes so far
fn prefix(s: *State) Error!std.ArrayList(u8) {
    var src: std.ArrayList(u8) = .empty;
    try src.appendSlice(s.a, "#include <string.h>\n#include <stdio.h>\n");
    for (s.includes.items) |inc| {
        if (inc.len > 0 and (inc[0] == '<' or inc[0] == '"'))
            try src.print(s.a, "#include {s}\n", .{inc})
        else
            try src.print(s.a, "#include \"{s}\"\n", .{inc});
    }
    return src;
}

/// the bytes of the data at label in assembly: the directives after it,
/// up to what isn't one
fn dataOf(a: std.mem.Allocator, text: []const u8, label: []const u8, out: *std.ArrayList(u8)) error{ OutOfMemory, Address, NotData }!void {
    const little = @import("builtin").cpu.arch.endian() == .little;
    var it = std.mem.splitScalar(u8, text, '\n');
    // the label: C's name, or with the _ some targets put before it
    while (it.next()) |raw| {
        const l = std.mem.trim(u8, raw, " \t\r");
        if (!std.mem.endsWith(u8, l, ":")) continue;
        const n = l[0 .. l.len - 1];
        if (std.mem.eql(u8, n, label) or (n.len == label.len + 1 and n[0] == '_' and std.mem.eql(u8, n[1..], label))) break;
    } else return error.NotData;
    while (it.next()) |raw| {
        var l = std.mem.trim(u8, raw, " \t\r");
        if (std.mem.indexOfAny(u8, l, "#;")) |k| if (std.mem.indexOfScalar(u8, l, '"') == null) {
            l = std.mem.trimEnd(u8, l[0..k], " \t");
        };
        if (l.len == 0) continue;
        const sp = std.mem.indexOfAny(u8, l, " \t") orelse l.len;
        const d = l[0..sp];
        const arg = std.mem.trim(u8, l[sp..], " \t");
        const width: usize = if (std.mem.eql(u8, d, ".byte")) 1 else if (std.mem.eql(u8, d, ".short") or std.mem.eql(u8, d, ".value") or std.mem.eql(u8, d, ".2byte") or std.mem.eql(u8, d, ".hword"))
            2
        else if (std.mem.eql(u8, d, ".long") or std.mem.eql(u8, d, ".int") or std.mem.eql(u8, d, ".4byte") or std.mem.eql(u8, d, ".word"))
            4
        else if (std.mem.eql(u8, d, ".quad") or std.mem.eql(u8, d, ".8byte") or std.mem.eql(u8, d, ".xword"))
            8
        else
            0;
        if (width != 0) {
            var vs = std.mem.splitScalar(u8, arg, ',');
            while (vs.next()) |v0| {
                const v = std.mem.trim(u8, v0, " \t");
                // a number, or what isn't one: a symbol, an address
                const x: i128 = std.fmt.parseInt(i128, v, 0) catch return error.Address;
                const u: u128 = @bitCast(x);
                for (0..width) |k| {
                    const sh: u7 = @intCast(8 * (if (little) k else width - 1 - k));
                    try out.append(a, @truncate(u >> sh));
                }
            }
            continue;
        }
        if (std.mem.eql(u8, d, ".zero") or std.mem.eql(u8, d, ".space") or std.mem.eql(u8, d, ".skip")) {
            var vs = std.mem.splitScalar(u8, arg, ',');
            const n = std.fmt.parseInt(usize, std.mem.trim(u8, vs.next() orelse return error.NotData, " \t"), 0) catch return error.NotData;
            const fill: u8 = if (vs.next()) |f| std.fmt.parseInt(u8, std.mem.trim(u8, f, " \t"), 0) catch return error.NotData else 0;
            try out.appendNTimes(a, fill, n);
            continue;
        }
        const zero_end = std.mem.eql(u8, d, ".asciz") or std.mem.eql(u8, d, ".string");
        if (zero_end or std.mem.eql(u8, d, ".ascii")) {
            if (arg.len < 2 or arg[0] != '"' or arg[arg.len - 1] != '"') return error.NotData;
            const q = arg[1 .. arg.len - 1];
            var k: usize = 0;
            while (k < q.len) : (k += 1) {
                if (q[k] != '\\') {
                    try out.append(a, q[k]);
                    continue;
                }
                k += 1;
                if (k >= q.len) return error.NotData;
                switch (q[k]) {
                    '0'...'7' => {
                        var v: u16 = 0;
                        var m: usize = 0;
                        while (m < 3 and k < q.len and q[k] >= '0' and q[k] <= '7') : (m += 1) {
                            v = v * 8 + (q[k] - '0');
                            k += 1;
                        }
                        k -= 1;
                        try out.append(a, @truncate(v));
                    },
                    'x' => {
                        var v: u16 = 0;
                        while (k + 1 < q.len and std.ascii.isHex(q[k + 1])) {
                            k += 1;
                            v = v * 16 + (std.fmt.charToDigit(q[k], 16) catch unreachable);
                        }
                        try out.append(a, @truncate(v));
                    },
                    'n' => try out.append(a, '\n'),
                    't' => try out.append(a, '\t'),
                    'r' => try out.append(a, '\r'),
                    'b' => try out.append(a, 8),
                    'f' => try out.append(a, 12),
                    else => |ch| try out.append(a, ch),
                }
            }
            if (zero_end) try out.append(a, 0);
            continue;
        }
        // anything else ends it: the next section, symbol or what's about it
        return;
    }
}

/// t as C type text, through __typeof__ so it reads as a type name anywhere;
/// false when t isn't a C type
fn spell(s: *State, t: Type, w: *std.ArrayList(u8)) Error!bool {
    const a = s.a;
    const lv = s.levels(t);
    const q: []const u8 = if (lv[0].@"const" and lv[0].@"volatile") "const volatile " else if (lv[0].@"const") "const " else if (lv[0].@"volatile") "volatile " else "";
    if (s.isPtr(t)) {
        try w.appendSlice(a, "__typeof__(");
        if (!try spell(s, try s.pointee(t), w)) return false;
        try w.print(a, " *{s})", .{q});
        return true;
    }
    try w.appendSlice(a, q);
    const name: []const u8 = switch (t.raw) {
        .void => "void",
        .bool => "_Bool",
        .schar => "signed char",
        .uchar => "unsigned char",
        .sshort => "short",
        .ushort => "unsigned short",
        .sint => "int",
        .uint => "unsigned",
        .slong => "long",
        .ulong => "unsigned long",
        .slonglong => "long long",
        .ulonglong => "unsigned long long",
        .float => "float",
        .lfloat => "double",
        else => {
            const e = s.entry(t) orelse return false;
            switch (e) {
                .@"opaque" => |n| try w.appendSlice(a, n),
                .arr => |x| {
                    try w.appendSlice(a, "__typeof__(");
                    if (!try spell(s, x.elem, w)) return false;
                    try w.print(a, "[{d}])", .{x.len});
                },
                .@"struct", .coroutine, .fnptr => return false,
            }
            return true;
        },
    };
    try w.appendSlice(a, name);
    return true;
}

/// built with -Dc-types=false: C has no types to give. @c(type, X) is an
/// error, and an @opaqueType has no layout or members
const NoInfo = struct {
    pub fn lookup(_: *NoInfo, s: *State, _: []const u8, at: ?SrcRef) Error!?Type {
        return s.fail(at, "this compiler was built without C types (-Dc-types=false)", .{});
    }
    pub fn constant(_: *NoInfo, s: *State, _: []const u8, at: ?SrcRef) Error!?i128 {
        return s.fail(at, "this compiler was built without C types (-Dc-types=false)", .{});
    }
    pub fn valueBytes(_: *NoInfo, s: *State, _: Type, _: []const u8, at: ?SrcRef) Error![]const u8 {
        return s.fail(at, "this compiler was built without C types (-Dc-types=false)", .{});
    }
    pub fn layoutOf(_: *NoInfo, _: *State, _: []const u8) Error!?types.Layout {
        return null;
    }
    pub fn member(_: *NoInfo, _: *State, _: Type, _: ?[]const u8, _: usize) Error!?State.Field {
        return null;
    }
    pub fn memberCount(_: *NoInfo, _: *State, _: Type) Error!usize {
        return 0;
    }
};

const AroInfo = struct {
    comp: ?*aro.Compilation = null,
    tree: ?*aro.Tree = null,
    /// how many @cincludes the parse saw
    seen: usize = std.math.maxInt(usize),
    /// what each opaque type made here is, by its C name
    names: std.StringHashMapUnmanaged(QualType) = .empty,
    /// an opaque type's members, flattened through unnamed ones
    raws: std.AutoHashMapUnmanaged(types.TypeIdx, []const Raw) = .empty,
    /// the ones asked for, kept: a Field points at its member
    fields: std.AutoHashMapUnmanaged(struct { types.TypeIdx, usize }, State.Field) = .empty,
    /// what's asked of C that isn't a name in it: each a declaration after
    /// the @cincludes, which C then says the type or value of
    asks: std.ArrayList([]const u8) = .empty,
    /// how many of them the parse saw
    asks_seen: usize = 0,
    /// the declaration's name for each C text asked, by kind and text
    asked: std.StringHashMapUnmanaged([]const u8) = .empty,

    /// the type a C type name names: C's words for its ints, "struct x",
    /// "union x", "enum x" or a typedef. null when C has no type by that name
    pub fn lookup(c: *CInfo, s: *State, name: []const u8, at: ?SrcRef) Error!?Type {
        // C's own words for its types
        const words = [_]struct { []const u8, QualType }{
            .{ "void", .void },                     .{ "_Bool", .bool },               .{ "char", .char },
            .{ "signed char", .schar },             .{ "unsigned char", .uchar },      .{ "short", .short },
            .{ "unsigned short", .ushort },         .{ "int", .int },                  .{ "unsigned", .uint },
            .{ "unsigned int", .uint },             .{ "long", .long },                .{ "unsigned long", .ulong },
            .{ "long long", .long_long },           .{ "unsigned long long", .ulong_long },
        };
        try c.parse(s, at);
        for (words) |w| if (std.mem.eql(u8, w[0], name)) return try c.toType(s, w[1], null, null, at);
        const qt = (try c.find(s, name)) orelse (try c.typeOfText(s, name, at)) orelse return null;
        return try c.toType(s, qt, name, null, at);
    }

    /// the type C text of a type names, more than a name: `int (*)[4]`,
    /// `__typeof__(qsort)`. null when it's no type: an expression isn't one
    fn typeOfText(c: *CInfo, s: *State, text: []const u8, at: ?SrcRef) Error!?QualType {
        const name = (try c.ask(s, 'q', text, "typedef __typeof__({s}) {s};\n", at)) orelse return null;
        const comp = c.comp.?;
        const tree = c.tree.?;
        for (tree.root_decls.items) |i| switch (i.get(tree)) {
            .typedef => |d| if (std.mem.eql(u8, tree.tokSlice(d.name_tok), name)) {
                if (d.qt.isInvalid()) return null;
                return switch (d.qt.type(comp)) {
                    .typeof => |t| if (t.expr == null) t.base else null,
                    else => null,
                };
            },
            else => {},
        };
        return null;
    }

    /// the value of C text that's an integer constant expression: what the
    /// @cincludes define, enum constants, sizeof, arithmetic on them. null
    /// when it isn't one
    pub fn constant(c: *CInfo, s: *State, text: []const u8, at: ?SrcRef) Error!?i128 {
        const name = (try c.ask(s, 'k', text, "static const __typeof__(({s})) {s} = ({s});\n", at)) orelse return null;
        const comp = c.comp.?;
        const tree = c.tree.?;
        for (tree.root_decls.items) |i| switch (i.get(tree)) {
            .variable => |v| if (std.mem.eql(u8, tree.tokSlice(v.name_tok), name)) {
                if (v.qt.isInvalid() or !v.qt.isInt(comp)) return null;
                const init = v.initializer orelse return null;
                const val = tree.value_map.get(init) orelse return null;
                return val.toInt(i128, comp);
            },
            else => {},
        };
        return null;
    }

    /// the name of the declaration decl makes of text, parsed after the
    /// @cincludes. decl's places are the text and the name, in that order
    /// (`{s}` each; a third is the text again). null when C didn't take it:
    /// then it's dropped, and the parse after is as if it was never asked
    fn ask(c: *CInfo, s: *State, kind: u8, text: []const u8, comptime decl: []const u8, at: ?SrcRef) Error!?[]const u8 {
        const key = try std.fmt.allocPrint(s.a, "{c}{s}", .{ kind, text });
        if (c.asked.get(key)) |name| {
            try c.parse(s, at);
            return name;
        }
        const name = try std.fmt.allocPrint(s.a, "__cshl_{c}{d}", .{ kind, c.asks.items.len });
        const n = comptime std.mem.count(u8, decl, "{s}");
        const line = if (n == 3)
            try std.fmt.allocPrint(s.a, decl, .{ text, name, text })
        else
            try std.fmt.allocPrint(s.a, decl, .{ text, name });
        try c.asks.append(s.a, line);
        try c.parse(s, at);
        const tree = c.tree.?;
        const there = for (tree.root_decls.items) |i| switch (i.get(tree)) {
            .typedef => |d| if (std.mem.eql(u8, tree.tokSlice(d.name_tok), name)) break true,
            .variable => |v| if (std.mem.eql(u8, tree.tokSlice(v.name_tok), name)) break true,
            else => {},
        } else false;
        if (!there) {
            // not C: parsed again without it when next needed
            _ = c.asks.pop();
            c.asks_seen = std.math.maxInt(usize);
            return null;
        }
        try c.asked.put(s.a, key, name);
        return name;
    }

    /// the C type a C type name names: "struct x", "union x", "enum x" or
    /// a typedef; what an opaque type made here is first
    fn find(c: *CInfo, s: *State, name: []const u8) Error!?QualType {
        if (c.names.get(name)) |qt| return qt;
        _ = s;
        const comp = c.comp.?;
        const tree = c.tree.?;
        const tag: ?[]const u8 = for ([_][]const u8{ "struct ", "union ", "enum " }) |p| {
            if (std.mem.startsWith(u8, name, p)) break name[p.len..];
        } else null;
        var best: ?QualType = null;
        for (tree.root_decls.items) |i| switch (i.get(tree)) {
            .struct_decl, .union_decl, .enum_decl => |d| if (tag) |t| {
                if (std.mem.eql(u8, recordName(comp, d.container_qt), t) and std.mem.startsWith(u8, name, kindOf(comp, d.container_qt)))
                    return d.container_qt;
            },
            .struct_forward_decl, .union_forward_decl, .enum_forward_decl => |d| if (tag) |t| {
                if (std.mem.eql(u8, recordName(comp, d.container_qt), t) and std.mem.startsWith(u8, name, kindOf(comp, d.container_qt)))
                    best = d.container_qt;
            },
            .typedef => |d| if (tag == null and std.mem.eql(u8, tree.tokSlice(d.name_tok), name)) return d.qt,
            else => {},
        };
        return best;
    }

    /// size and alignment of the opaque type with this C name, if C has it
    pub fn layoutOf(c: *CInfo, s: *State, name: []const u8) Error!?types.Layout {
        try c.parse(s, null);
        const qt = (try c.find(s, name)) orelse return null;
        const comp = c.comp.?;
        const size = qt.sizeofOrNull(comp) orelse return null;
        return .{ .size = size, .alignment = @intCast(qt.alignof(comp)) };
    }

    /// the k'th member of the opaque type t, or the one named name
    pub fn member(c: *CInfo, s: *State, t: Type, name: ?[]const u8, k: usize) Error!?State.Field {
        const raws = try c.membersOf(s, t);
        const at: usize = if (name) |n| for (raws, 0..) |r, j| {
            if (std.mem.eql(u8, r.name, n)) break j;
        } else return null else k;
        if (at >= raws.len) return null;
        if (c.fields.get(.{ t.raw, at })) |f| return f;
        const r = raws[at];
        const opaque_name = s.types.get(t.raw).@"opaque";
        // a member whose type has no name: C can still say it
        const ctx = try std.fmt.allocPrint(s.a, "__typeof__((({s} *)0)->{s})", .{ opaque_name, r.name });
        const ft = try c.toType(s, r.qt, null, ctx, null);
        const m = try s.a.create(types.TypeMap.StructMember);
        m.* = .{ .type = ft, .value = "".ptr, .name = r.name };
        const f: State.Field = .{ .off = r.off, .T = ft, .m = m, .index = at };
        try c.fields.put(s.a, .{ t.raw, at }, f);
        return f;
    }
    pub fn memberCount(c: *CInfo, s: *State, t: Type) Error!usize {
        return (try c.membersOf(s, t)).len;
    }

    fn membersOf(c: *CInfo, s: *State, t: Type) Error![]const Raw {
        if (c.raws.get(t.raw)) |r| return r;
        try c.parse(s, null);
        var out: std.ArrayList(Raw) = .empty;
        if (try c.find(s, s.types.get(t.raw).@"opaque")) |qt| if (qt.getRecord(c.comp.?)) |rec|
            try c.flatten(s, &out, rec, 0);
        try c.raws.put(s.a, t.raw, out.items);
        return out.items;
    }
    fn flatten(c: *CInfo, s: *State, out: *std.ArrayList(Raw), rec: aro.Type.Record, base: usize) Error!void {
        const comp = c.comp.?;
        if (rec.layout == null) return;
        for (rec.fields) |f| {
            // a bitfield isn't at a byte: C reads it, and so isn't a member here
            if (f.bit_width.unpack() != null) continue;
            const off = base + f.layout.offset_bits / 8;
            if (f.name_tok == 0) {
                // an unnamed struct or union: its members are this one's
                if (f.qt.getRecord(comp)) |inner| try c.flatten(s, out, inner, off);
                continue;
            }
            try out.append(s.a, .{ .name = f.name.lookup(comp), .off = off, .qt = f.qt });
        }
    }

    /// the compiler's type for a C type. name is what C calls it, if it was
    /// asked for by name; else a nameless struct or union is named by its
    /// typedef, or by ctx, C text of its type
    fn toType(c: *CInfo, s: *State, qt0: QualType, name0: ?[]const u8, ctx: ?[]const u8, at: ?SrcRef) Error!Type {
        const comp = c.comp.?;
        // qualifiers, through typedefs; the nearest typedef names a record
        var cst = false;
        var vol = false;
        var res = false;
        var named: ?[]const u8 = name0;
        var qt = qt0;
        while (true) {
            cst = cst or qt.@"const";
            vol = vol or qt.@"volatile";
            res = res or qt.restrict;
            switch (qt.type(comp)) {
                .typeof => |t| qt = t.base,
                .typedef => |t| {
                    if (named == null) named = t.name.lookup(comp);
                    qt = t.base;
                },
                else => break,
            }
        }
        var t = try c.bare(s, qt, named orelse ctx, at);
        if (cst or vol or res) {
            const lv = try s.a.dupe(types.Decor, s.levels(t));
            if (cst) lv[0].@"const" = true;
            if (vol) lv[0].@"volatile" = true;
            if (res and lv.len > 1) lv[0].@"*" = .restrict;
            t = try s.withLevels(t, lv);
        }
        return t;
    }

    fn bare(c: *CInfo, s: *State, qt: QualType, named: ?[]const u8, at: ?SrcRef) Error!Type {
        const comp = c.comp.?;
        switch (qt.type(comp)) {
            .void => return s.mk(.void),
            .bool => return s.mk(.bool),
            .int => |i| return s.mk(switch (i) {
                // C's char is neither signed char nor unsigned char
                .char => return c.opaqueType(s, "char", qt),
                .schar => .schar,
                .uchar => .uchar,
                .short => .sshort,
                .ushort => .ushort,
                .int => .sint,
                .uint => .uint,
                .long => .slong,
                .ulong => .ulong,
                .long_long => .slonglong,
                .ulong_long => .ulonglong,
                // __int128 and the like: C's, by C's name
                else => return c.asC(s, qt),
            }),
            // an enum is its integer type
            .@"enum" => |e| return if (e.tag) |tag| c.toType(s, tag, null, null, at) else s.mk(.uint),
            .pointer => |p| {
                if (p.child.base(comp).type == .func) return c.func(s, p.child, at);
                return s.ptrTo(try c.toType(s, p.child, null, null, at));
            },
            .array => |arr| switch (arr.len) {
                .fixed, .static => |n| return s.arrOf(n, try c.toType(s, arr.elem, null, null, at)),
                else => return c.no(s, qt, "has no length", at),
            },
            .func => return c.func(s, qt, at),
            .@"struct", .@"union" => |rec| {
                const kind = if (qt.type(comp) == .@"struct") "struct " else "union ";
                const name = if (!rec.isAnonymous(comp))
                    try std.fmt.allocPrint(s.a, "{s}{s}", .{ kind, rec.name.lookup(comp) })
                else
                    named orelse return c.no(s, qt, "has no name C knows it by", at);
                return c.opaqueType(s, name, qt);
            },
            .float => |f| switch (f) {
                .float => return s.mk(.float),
                .double => return s.mk(.lfloat),
                // long double and the rest: opaque, by C's name
                else => return c.asC(s, qt),
            },
            // whatever else cshl doesn't make of its own: opaque, by C's
            // name, laid out as C has it
            else => return c.asC(s, qt),
        }
    }

    /// qt as @opaqueType of C's own name for it
    fn asC(c: *CInfo, s: *State, qt: QualType) Error!Type {
        var w: std.Io.Writer.Allocating = .init(s.a);
        // its name without its qualifiers: those are the type's own levels
        qt.unqualified().print(c.comp.?, &w.writer) catch return error.OutOfMemory;
        return c.opaqueType(s, w.written(), qt);
    }

    fn func(c: *CInfo, s: *State, qt: QualType, at: ?SrcRef) Error!Type {
        const f = qt.base(c.comp.?).type.func;
        if (f.kind != .normal) return c.no(s, qt, "takes any arguments: it has no @fnptr", at);
        const args = try s.a.alloc(Type, f.params.len);
        for (f.params, args) |p, *a| a.* = try c.toType(s, p.qt, null, null, at);
        return s.fnptrOf(args, try c.toType(s, f.return_type, null, null, at));
    }

    /// @opaqueType(name), which is qt, with its layout when C has one
    fn opaqueType(c: *CInfo, s: *State, name: []const u8, qt: QualType) Error!Type {
        const idx = try s.intern(.{ .@"opaque" = name });
        try c.names.put(s.a, s.types.get(idx).@"opaque", qt);
        if (qt.sizeofOrNull(c.comp.?)) |size| {
            const alignment = qt.alignof(c.comp.?);
            // Aro sizes a float by its bits: an 80-bit long double is 10, and
            // C's sizeof is 16. a size is always a multiple of the alignment
            s.types.setLayout(idx, .{ .size = std.mem.alignForward(u64, size, alignment), .alignment = @intCast(alignment) });
        }
        return s.mk(idx);
    }

    fn no(c: *CInfo, s: *State, qt: QualType, why: []const u8, at: ?SrcRef) Error {
        var buf: [256]u8 = undefined;
        var w: std.Io.Writer = .fixed(&buf);
        qt.print(c.comp.?, &w) catch {};
        return s.fail(at, "C's {s} {s}", .{ w.buffered(), why });
    }

    /// C's value of text as a T: its bytes, as C lays a T out. C works it
    /// out itself: `const T cshl_v = (text);` compiled to assembly, where
    /// cshl_v's initializer is its bytes, for the target. nothing is linked
    /// or run, so the @cincludes can be anything; kept until a header it read
    /// changes
    pub fn valueBytes(_: *CInfo, s: *State, T: Type, text: []const u8, at: ?SrcRef) Error![]const u8 {
        const a = s.a;
        const io = s.io;
        if (s.holdsPtr(T)) return s.fail(at, "a {f} holds an address, which only exists when the program runs", .{fmt.fmtT(s, T)});
        var spelled: std.ArrayList(u8) = .empty;
        if (!try spell(s, T, &spelled)) return s.fail(at, "a {f} isn't a C type: @c's compile-time values are C's", .{fmt.fmtT(s, T)});
        var src = try prefix(s);
        try src.print(a, "const __typeof__({s}) cshl_v = ({s});\n", .{ spelled.items, text });
        const dir = ".zig-cache/cshl-c";
        const key = std.hash.Wyhash.hash(0, src.items);
        const out_path = try std.fmt.allocPrint(a, dir ++ "/cval-{x:0>16}.s", .{key});
        const dep_path = try std.fmt.allocPrint(a, "{s}.d", .{out_path});
        const cwd = std.Io.Dir.cwd();
        if (!deps.fresh(io, a, out_path, dep_path)) {
            const tmp = try std.fmt.allocPrint(a, dir ++ "/cval-{x:0>16}-{x}", .{ key, @intFromPtr(s) });
            const in_path = try std.fmt.allocPrint(a, "{s}.c", .{tmp});
            const tmp_out = try std.fmt.allocPrint(a, "{s}.s", .{tmp});
            const tmp_dep = try std.fmt.allocPrint(a, "{s}.d", .{tmp});
            cwd.createDirPath(io, dir) catch return s.fail(at, "can't make " ++ dir, .{});
            cwd.writeFile(io, .{ .sub_path = in_path, .data = src.items }) catch return s.fail(at, "can't write {s}", .{in_path});
            const cc = std.process.run(a, io, .{ .argv = &.{ s.zig, "cc", "-std=gnu11", "-w", "-S", "-MD", "-MF", tmp_dep, "-o", tmp_out, in_path } }) catch
                return s.fail(at, "can't run {s} cc", .{s.zig});
            cwd.deleteFile(io, in_path) catch {};
            if (!cc.term.success()) return s.fail(at, "C can't make a {f} of `{s}`:\n{s}", .{ fmt.fmtT(s, T), text, cc.stderr });
            // the rule first: a value that's there always has its rule beside it
            cwd.rename(tmp_dep, cwd, dep_path, io) catch return s.fail(at, "can't write {s}", .{dep_path});
            cwd.rename(tmp_out, cwd, out_path, io) catch return s.fail(at, "can't write {s}", .{out_path});
        }
        const asm_text = cwd.readFileAlloc(io, out_path, a, .limited(1 << 30)) catch return s.fail(at, "can't read {s}", .{out_path});
        var bytes: std.ArrayList(u8) = .empty;
        dataOf(a, asm_text, "cshl_v", &bytes) catch |e| switch (e) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Address => return s.fail(at, "C's `{s}` holds an address, which only exists when the program runs", .{text}),
            error.NotData => return s.fail(at, "C's `{s}` isn't data the compiler can read: see {s}", .{ text, out_path }),
        };
        const size = try s.size(T);
        if (bytes.items.len != size) return s.fail(at, "C's `{s}` is {d} bytes, and a {f} is {d}", .{ text, bytes.items.len, fmt.fmtT(s, T), size });
        return bytes.items;
    }

    fn parse(c: *CInfo, s: *State, at: ?SrcRef) Error!void {
        const includes = s.includes.items;
        if (c.tree != null and c.seen == includes.len and c.asks_seen == c.asks.items.len) return;
        const a = s.a;
        const io = s.io;
        const src = try prefix(s);
        // named by what it includes: the same includes are preprocessed once,
        // and compilers running side by side (ccshl --test) don't share a file
        const dir = ".zig-cache/cshl-c";
        // the flags too: a .i made with others isn't this one
        const key = std.hash.Wyhash.hash(std.hash.Wyhash.hash(0, std.mem.join(a, " ", &pp_flags) catch return error.OutOfMemory), src.items);
        const out_path = try std.fmt.allocPrint(a, dir ++ "/ctype-{x:0>16}.i", .{key});
        // the headers it read: one changed since, and it's made again
        const dep_path = try std.fmt.allocPrint(a, "{s}.d", .{out_path});
        const cwd = std.Io.Dir.cwd();
        if (!deps.fresh(io, a, out_path, dep_path)) {
            // written under this State's own names, then moved into place whole
            const tmp = try std.fmt.allocPrint(a, dir ++ "/ctype-{x:0>16}-{x}", .{ key, @intFromPtr(s) });
            const in_path = try std.fmt.allocPrint(a, "{s}.c", .{tmp});
            const tmp_out = try std.fmt.allocPrint(a, "{s}.i", .{tmp});
            const tmp_dep = try std.fmt.allocPrint(a, "{s}.d", .{tmp});
            cwd.createDirPath(io, dir) catch return s.fail(at, "can't make " ++ dir, .{});
            cwd.writeFile(io, .{ .sub_path = in_path, .data = src.items }) catch return s.fail(at, "can't write {s}", .{in_path});
            const argv = try std.mem.concat(a, []const u8, &.{ &.{ s.zig, "cc" }, &pp_flags, &.{ "-MD", "-MF", tmp_dep, "-o", tmp_out, in_path } });
            const cc = std.process.run(a, io, .{ .argv = argv }) catch
                return s.fail(at, "can't run {s} cc", .{s.zig});
            cwd.deleteFile(io, in_path) catch {};
            if (!cc.term.success()) return s.fail(at, "the @cincludes didn't preprocess:\n{s}", .{cc.stderr});
            // the rule first: a .i that's there always has its rule beside it
            cwd.rename(tmp_dep, cwd, dep_path, io) catch return s.fail(at, "can't write {s}", .{dep_path});
            cwd.rename(tmp_out, cwd, out_path, io) catch return s.fail(at, "can't write {s}", .{out_path});
        }

        const comp = try a.create(aro.Compilation);
        const diags = try a.create(aro.Diagnostics);
        diags.* = .{ .output = .ignore };
        comp.* = aro.Compilation.init(.{ .gpa = a, .arena = a, .io = io, .diagnostics = diags, .environ_map = null }) catch
            return error.OutOfMemory;
        const d = try a.create(aro.Driver);
        d.* = .{ .comp = comp, .diagnostics = diags, .aro_name = "aro" };
        var macros: std.ArrayList(u8) = .empty;
        var discard_buf: [256]u8 = undefined;
        var discarding: std.Io.Writer.Discarding = .init(&discard_buf);
        // already expanded: no includes
        _ = d.parseArgs(&discarding.writer, &macros, &.{ "aro", "-std=gnu11", "-nostdinc", out_path }) catch
            return s.fail(at, "aro didn't take its arguments", .{});
        if (d.inputs.items.len != 1) return s.fail(at, "aro didn't take its input", .{});
        const builtin = comp.generateBuiltinMacros(.include_system_defines) catch return s.fail(at, "aro's builtin macros failed", .{});
        const pp = try a.create(aro.Preprocessor);
        // what's asked follows the @cincludes, as if written after them
        var all: std.ArrayList(u8) = .empty;
        try all.appendSlice(a, comp.getSource(d.inputs.items[0].id).buf);
        try all.append(a, '\n');
        for (c.asks.items) |line| try all.appendSlice(a, line);
        const main = comp.addSourceFromBuffer("<cshl>", all.items) catch return s.fail(at, "aro couldn't read the @cincludes", .{});
        pp.* = aro.Preprocessor.init(comp, .{ .base_file = main.id }) catch return error.OutOfMemory;
        pp.preprocessSources(.{ .main = main, .builtin = builtin }) catch return s.fail(at, "aro couldn't read the @cincludes", .{});
        const tree = try a.create(aro.Tree);
        tree.* = aro.Parser.parse(pp) catch return s.fail(at, "aro couldn't parse the @cincludes", .{});
        c.comp = comp;
        c.tree = tree;
        c.seen = includes.len;
        c.asks_seen = c.asks.items.len;
        // what was looked up is looked up again, in the new parse
        c.names = .empty;
        c.raws = .empty;
        c.fields = .empty;
    }
};

fn recordName(comp: *const aro.Compilation, qt: QualType) []const u8 {
    return switch (qt.base(comp).type) {
        .@"struct", .@"union" => |r| r.name.lookup(comp),
        .@"enum" => |e| e.name.lookup(comp),
        else => "",
    };
}
fn kindOf(comp: *const aro.Compilation, qt: QualType) []const u8 {
    return switch (qt.base(comp).type) {
        .@"struct" => "struct ",
        .@"union" => "union ",
        else => "enum ",
    };
}
