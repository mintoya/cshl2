//! The lowered program as C: each runtime function version is a C function,
//! each register a local, the ROM a byte array.
const std = @import("std");
const List = std.ArrayList;
const Writer = std.Io.Writer;
const types = @import("types.zig");
const Type = types.Type;
const Decor = types.Decor;
const irm = @import("ir.zig");
const cir = irm.c;
const lower = @import("lower.zig");
const State = lower.State;
const Version = lower.Version;
const Val = lower.Val;
const fmt = @import("fmt.zig");
const astm = @import("ast.zig");

pub const Error = lower.Error || Writer.Error;

const regframe = @import("regframe.zig");

const Gen = struct {
    reuse: bool,
    s: *State,
    decls: Writer.Allocating,
    names: std.AutoHashMapUnmanaged(u64, []const u8) = .empty,
    n: u32 = 0,
    /// each file's line starts, for #line
    lines: std.AutoHashMapUnmanaged(*const astm.FileItem, []const u32) = .empty,
    /// the file and line C takes the next line to be at: null while it's the C file's own
    at_src: ?*const astm.FileItem = null,
    at_line: u32 = 0,

    /// the line, from 1, that off is on
    fn lineOf(g: *Gen, src: *const astm.FileItem, off: u32) Error!u32 {
        const starts = g.lines.get(src) orelse blk: {
            var l: List(u32) = .empty;
            try l.append(g.s.a, 0);
            for (src.disk.content, 0..) |ch, k| if (ch == '\n') try l.append(g.s.a, @intCast(k + 1));
            try g.lines.put(g.s.a, src, l.items);
            break :blk l.items;
        };
        var lo: usize = 0;
        var hi: usize = starts.len;
        while (hi - lo > 1) {
            const mid = (lo + hi) / 2;
            if (starts[mid] <= off) lo = mid else hi = mid;
        }
        return @intCast(lo + 1);
    }

    /// a #line before the next line when the source it's from isn't where C takes it to be
    fn key(t: Type) u64 {
        var x = t;
        x.decorators.@"&" = false;
        x.decorators.@"comptime" = false;
        return @as(u64, @backingInt(x.raw)) << 32 | @as(u32, @bitCast(x.decorators));
    }

    fn volatileAccess(g: *Gen, t: Type, indirect: bool) bool {
        if (indirect and !g.s.isPtr(t)) return false;
        return g.s.levels(t)[@intFromBool(indirect)].@"volatile";
    }

    /// t's C spelling, as a declaration's type; typedefs it needs go first
    fn ctype(g: *Gen, t0: Type) Error![]const u8 {
        const s = g.s;
        var t = t0;
        t.decorators.@"&" = false;
        t.decorators.@"comptime" = false;
        if (g.names.get(key(t))) |n| return n;
        const a = s.a;
        const lv = s.levels(t);
        const q = lv[0];
        const quals: []const u8 = if (q.@"const" and q.@"volatile") "const volatile " else if (q.@"const") "const " else if (q.@"volatile") "volatile " else "";
        var name: []const u8 = undefined;
        // a qualified struct, array or function pointer: the same C type, qualified
        if (lv.len == 1 and State.isUser(t.raw) and quals.len != 0) {
            const nl = try a.dupe(Decor, lv);
            nl[0].@"const" = false;
            nl[0].@"volatile" = false;
            name = try std.fmt.allocPrint(a, "{s}{s}", .{ quals, try g.ctype(try s.withLevels(t, nl)) });
            try g.names.put(a, key(t), name);
            return name;
        }
        if (lv.len > 1) {
            const pointee = try s.withLevels(t, lv[1..]);
            const pn = try g.ctype(pointee);
            const id = g.n;
            g.n += 1;
            try g.decls.writer.print("typedef {s} *{s}t{d};\n", .{ pn, if (q.@"*" == .restrict) "restrict " else "", id });
            name = try std.fmt.allocPrint(a, "t{d}{s}", .{ id, if (q.@"const") " const" else if (q.@"volatile") " volatile" else "" });
        } else if (State.isUser(t.raw)) {
            switch (s.types.get(t.raw)) {
                .@"opaque" => |n| name = try std.fmt.allocPrint(a, "{s}{s}", .{ quals, n }),
                .arr => |x| {
                    var e = x.elem;
                    e.decorators.@"comptime" = false;
                    const en = try g.ctype(e);
                    const id = g.n;
                    g.n += 1;
                    try g.decls.writer.print("typedef struct {{ {s} v[{d}]; }} t{d};\n", .{ en, x.len, id });
                    name = try std.fmt.allocPrint(a, "{s}t{d}", .{ quals, id });
                },
                .fnptr => |ts| {
                    var ps: List(u8) = .empty;
                    for (ts[0 .. ts.len - 1]) |p| {
                        if (p.raw == .void and !s.isPtr(p) and !p.decorators.@"&") continue;
                        if (ps.items.len != 0) try ps.appendSlice(a, ", ");
                        try ps.appendSlice(a, try g.ctype(p));
                        // a reference is passed as where it is
                        if (p.decorators.@"&") try ps.appendSlice(a, " *");
                    }
                    if (ps.items.len == 0) try ps.appendSlice(a, "void");
                    const r = ts[ts.len - 1];
                    const rn = if (r.decorators.@"&") try std.fmt.allocPrint(a, "{s} *", .{try g.ctype(r)}) else try g.ctype(r);
                    const id = g.n;
                    g.n += 1;
                    try g.decls.writer.print("typedef {s} (*t{d})({s});\n", .{ rn, id, ps.items });
                    name = try std.fmt.allocPrint(a, "{s}t{d}", .{ quals, id });
                },
                .coroutine => |c| {
                    var fields: List(u8) = .empty;
                    for (s.versions.items[c.version].framed.?.fields, 0..) |field, k| {
                        if ((try s.size(field.T)) == 0) continue;
                        try fields.print(a, " {s} f{d};", .{ try g.ctype(field.T), k });
                    }
                    const id = g.n;
                    g.n += 1;
                    try g.decls.writer.print("typedef struct {{{s} }} t{d};\n", .{ fields.items, id });
                    name = try std.fmt.allocPrint(a, "{s}t{d}", .{ quals, id });
                },
                .@"struct" => |ms| {
                    const id = g.n;
                    g.n += 1;
                    try g.decls.writer.print("typedef struct t{d} t{d};\n", .{ id, id });
                    const bare = try std.fmt.allocPrint(a, "t{d}", .{id});
                    name = try std.fmt.allocPrint(a, "{s}{s}", .{ quals, bare });
                    try g.names.put(a, key(t), name);
                    // Shared construction storage may expose overlapping
                    // views. Its C representation must allocate those bytes
                    // once, rather than allocate a C field for every name.
                    var sequential: usize = 0;
                    var sequential_alignment: u16 = 1;
                    var shared = false;
                    for (ms) |m| {
                        if (!m.field or s.isCt(m.type)) continue;
                        const l = try s.layout(m.type);
                        sequential_alignment = @max(sequential_alignment, l.alignment);
                        sequential = std.mem.alignForward(usize, sequential, l.alignment);
                        if (m.offset) |off| if (off != sequential) {
                            shared = true;
                        };
                        sequential += l.size;
                    }
                    const storage_layout = try s.layout(t);
                    if (sequential_alignment != storage_layout.alignment or
                        std.mem.alignForward(usize, sequential, sequential_alignment) != storage_layout.size) shared = true;
                    if (shared) {
                        // one block of bytes, aligned as C99 can: by a union
                        // with every type that's viewed in it
                        var views: List(u8) = .empty;
                        for (ms, 0..) |m, k| {
                            if (!m.field or s.isCt(m.type)) continue;
                            if ((try s.size(m.type)) != 0) try views.print(a, " {s} f{d};", .{ try g.ctype(m.type), k });
                            if (m.storage) |st| if (st.type) |bt| if (!s.isCt(bt) and (try s.size(bt)) != 0)
                                try views.print(a, " {s} s{d};", .{ try g.ctype(bt), k });
                        }
                        try g.decls.writer.print("struct {s} {{ union {{ unsigned char storage[{d}];{s} }} u; }};\n", .{ bare, storage_layout.size, views.items });
                        return name;
                    }
                    var fields: List(u8) = .empty;
                    for (ms, 0..) |m, k| {
                        if (!m.field or s.isCt(m.type)) continue;
                        if ((try s.size(m.type)) == 0) continue;
                        try fields.print(a, " {s} f{d};", .{ try g.ctype(m.type), k });
                    }
                    try g.decls.writer.print("struct {s} {{{s} }};\n", .{ bare, fields.items });
                    return name;
                },
            }
        } else {
            const base: []const u8 = switch (t.raw) {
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
                else => return s.fail(null, "a {f} is only known while compiling: it can't be in C", .{fmt.fmtT(s, t)}),
            };
            name = try std.fmt.allocPrint(a, "{s}{s}", .{ quals, base });
        }
        try g.names.put(a, key(t), name);
        return name;
    }

    /// a version's name in C: an @extern's is its own, else f and its id
    fn fnName(g: *Gen, id: u32) Error![]const u8 {
        return externName(g.s, id) orelse try std.fmt.allocPrint(g.s.a, "f{d}", .{id});
    }

    fn isVoid(g: *Gen, t: Type) bool {
        return t.raw == .void and !g.s.isPtr(t);
    }

    /// r{d} gets the value written between setStart and setEnd. a struct
    /// gets it through one it's copied from, which is initialized with it:
    /// C can't assign a struct with a const member, only initialize one
    fn setStart(g: *Gen, w: *std.Io.Writer, v: *Version, d: u32) Error!void {
        const t = v.regs.items[d];
        if (State.isUser(t.raw) and !g.s.isPtr(t))
            try w.print("{{ {s} cshl_v = ", .{try g.ctype(t)})
        else
            try w.print("r{d} = ", .{d});
    }
    fn setEnd(g: *Gen, w: *std.Io.Writer, v: *Version, d: u32) Error!void {
        const t = v.regs.items[d];
        if (State.isUser(t.raw) and !g.s.isPtr(t))
            try w.print("; {s}(&r{d}, &cshl_v, sizeof r{d}); }}\n", .{ if (g.volatileAccess(t, false)) "cshl_vcpy" else "memcpy", d, d })
        else
            try w.writeAll(";\n");
    }

    fn signature(g: *Gen, v: *Version, name: []const u8) Error![]const u8 {
        var ps: List(u8) = .empty;
        const a = g.s.a;
        for (v.args, 0..) |t, k| {
            if (k != 0) try ps.appendSlice(a, ", ");
            try ps.print(a, "{s} a{d}", .{ try g.ctype(t), k });
        }
        if (v.args.len == 0) try ps.appendSlice(a, "void");
        return std.fmt.allocPrint(a, "{s} {s}({s})", .{ try g.ctype(v.ret), name, ps.items });
    }

    fn body(g: *Gen, v: *Version, w: *Writer) Error!void {
        const s = g.s;
        var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
        defer arena.deinit();
        const a = arena.allocator();
        const external = v.framed != null;
        const slots: regframe.Slots = if (external) v.framed.?.slots else if (g.reuse and v.regs.items.len > 1) try regframe.allocate(a, s, v, false) else .{};
        var field: usize = regframe.first_register;
        for (v.regs.items, 0..) |t, k| {
            if (slots.get(@intCast(k)) != k) continue;
            if (g.isVoid(t)) continue;
            if (external and slots.regs[k].persistent != 0) {
                // Keep @regname references in opaque C bound to the same lvalue.
                if (try s.size(t) != 0) {
                    try w.print("#define r{d} (a0->f{d})\n", .{ k, field });
                } else try w.print("  {s} r{d};\n", .{ try g.ctype(try regframe.writable(s, t)), k });
                field += 1;
                continue;
            }
            const rt = try regframe.writable(s, t);
            try w.print("  {s} r{d};\n", .{ try g.ctype(rt), k });
        }
        // Recompute derived addresses before the entry dispatch, including
        // on resumes that jump past the original ldp.
        if (external) for (v.ir.items) |it| {
            if (it.node != .ldp) continue;
            const x = it.node.ldp;
            if (slots.regs[x.d].rebuild != 0)
                try w.print("  r{d} = &r{d};\n", .{ x.d, slots.get(x.l) });
        };
        var loops: List(u32) = .empty;
        var nloops: u32 = 0;
        var depth: usize = 1;
        g.at_src = null;
        if (external) {
            if (g.isVoid(v.ret))
                try w.writeAll("  if (a0->f0 == 1) return;\n")
            else
                try w.print("  if (a0->f0 == 1) return ({s}){{0}};\n", .{try g.ctype(v.ret)});
            var id: u32 = 1;
            for (v.ir.items) |inst| {
                if (inst.node != .@"suspend") continue;
                if (id == 1) try w.writeAll("  switch (a0->f0) {\n");
                id += 1;
                try w.print("    case {d}: goto resume{d};\n", .{ id, id });
            }
            if (id != 1) try w.writeAll("  }\n");
        }
        var resume_id: u32 = 1;
        for (v.ir.items) |it| {
            const n = it.node;
            if (n == .pin) continue;
            if (external and n == .arg) continue;
            if (n == .mov and n.mov.kind == cir.MOV_VV and n.mov.l != n.mov.r and
                slots.get(n.mov.l) == slots.get(n.mov.r)) continue;
            if (external and n == .ldp and slots.regs[n.ldp.d].rebuild != 0) continue;
            // one line each: C takes the next to be one further on
            defer if (g.at_src != null) {
                g.at_line += 1;
                if (n == .c) g.at_line += @intCast(std.mem.count(u8, n.c.sring.ptr[0..n.c.sring.len], "\n"));
            };
            switch (n) {
                .endif, .endloop => depth -= 1,
                .@"else" => depth -= 1,
                else => {},
            }
            for (0..depth) |_| try w.writeAll("  ");
            switch (n) {
                .mov => |m| if (m.size != 0) {
                    const dp = m.kind == cir.MOV_VP or m.kind == cir.MOV_PP;
                    const sp = m.kind == cir.MOV_PV or m.kind == cir.MOV_PP;
                    const vol = g.volatileAccess(v.regs.items[m.r], dp) or g.volatileAccess(v.regs.items[m.l], sp);
                    try w.print("{s}({s}r{d}, {s}r{d}, {d});\n", .{ if (vol) "cshl_vcpy" else "memcpy", if (dp) "" else "&", slots.get(m.r), if (sp) "" else "&", slots.get(m.l), m.size });
                } else try w.writeAll(";\n"),
                .rom => |r| {
                    const len = try s.size(v.regs.items[r.d]);
                    // the bytes themselves, unless an address is among them:
                    // that's only known as a place in rom
                    const addr = for (s.rom_relocs.items) |x| {
                        if (r.off < x.at + @sizeOf(usize) and x.at < r.off + len) break true;
                    } else false;
                    const end = @min(r.off + len, s.rom.items.len);
                    const bytes: []const u8 = if (r.off < end) s.rom.items[r.off..end] else &.{};
                    if (addr) {
                        try w.print("memcpy(&r{d}, cshl_rom + {d}, sizeof r{d});\n", .{ slots.get(r.d), r.off, slots.get(r.d) });
                    } else if (std.mem.allEqual(u8, bytes, 0)) {
                        try w.print("memset(&r{d}, 0, {d});\n", .{ slots.get(r.d), len });
                    } else {
                        try w.print("memcpy(&r{d}, \"", .{slots.get(r.d)});
                        for (0..len) |k| try w.print("\\x{x:0>2}", .{if (k < bytes.len) bytes[k] else 0});
                        try w.print("\", {d});\n", .{len});
                    }
                },
                .math => |m| {
                    const op: []const u8 = switch (m.op) {
                        cir.MathKind_add => "+",
                        cir.MathKind_sub => "-",
                        cir.MathKind_mul => "*",
                        cir.MathKind_div => "/",
                        cir.MathKind_mod => "%",
                        cir.MathKind_band => "&",
                        cir.MathKind_bor => "|",
                        cir.MathKind_bxor => "^",
                        cir.MathKind_shl => "<<",
                        cir.MathKind_shr => ">>",
                        cir.MathKind_eq => "==",
                        cir.MathKind_ne => "!=",
                        cir.MathKind_lt => "<",
                        cir.MathKind_gt => ">",
                        cir.MathKind_le => "<=",
                        cir.MathKind_ge => ">=",
                        cir.MathKind_and => "&&",
                        cir.MathKind_or => "||",
                        cir.MathKind_xor => "!=",
                        else => "",
                    };
                    if (m.op == cir.MathKind_cmp)
                        try w.print("r{d} = (r{d} > r{d}) - (r{d} < r{d});\n", .{ slots.get(m.d), slots.get(m.l), slots.get(m.r), slots.get(m.l), slots.get(m.r) })
                    else
                        try w.print("r{d} = r{d} {s} r{d};\n", .{ slots.get(m.d), slots.get(m.l), op, slots.get(m.r) });
                },
                .cast => |c| try w.print("r{d} = ({s})r{d};\n", .{ slots.get(c.d), try g.ctype(v.regs.items[c.d]), slots.get(c.l) }),
                .@"fn" => |f| try w.print("r{d} = {s};\n", .{ slots.get(f.d), try g.fnName(@intCast(f.fnid)) }),
                .call => |c| {
                    const void_ = g.isVoid(v.regs.items[c.d]);
                    if (!void_) try g.setStart(w, v, slots.get(c.d));
                    try w.print("r{d}(", .{slots.get(c.@"fn")});
                    var k: usize = 0;
                    while (c.args[k] != cir.Reg_term) : (k += 1) try w.print("{s}r{d}", .{ if (k == 0) "" else ", ", slots.get(c.args[k]) });
                    try w.writeAll(")");
                    if (void_) try w.writeAll(";\n") else try g.setEnd(w, v, slots.get(c.d));
                },
                .arg => |x| {
                    try g.setStart(w, v, slots.get(x.d));
                    try w.print("a{d}", .{x.idx});
                    try g.setEnd(w, v, slots.get(x.d));
                },
                .ret, .@"suspend" => |r| {
                    if (n == .@"suspend") resume_id += 1;
                    if (external) {
                        if (n == .@"suspend")
                            try w.print("a0->f0 = {d}; ", .{resume_id})
                        else
                            try w.writeAll("a0->f0 = 1; ");
                    }
                    if (r != cir.Reg_term)
                        try w.print("return r{d};", .{slots.get(r)})
                    else if (g.isVoid(v.ret))
                        try w.writeAll("return;")
                    else
                        try w.print("return ({s}){{0}};", .{try g.ctype(v.ret)});
                    if (n == .@"suspend") try w.print(" resume{d}:;", .{resume_id});
                    try w.writeByte('\n');
                },
                .pin => unreachable,
                .ldp => |x| try w.print("r{d} = &r{d};\n", .{ slots.get(x.d), slots.get(x.l) }),
                .@"if" => |r| {
                    try w.print("if (r{d}) {{\n", .{slots.get(r)});
                    depth += 1;
                },
                .@"else" => {
                    try w.writeAll("} else {\n");
                    depth += 1;
                },
                .endif => try w.writeAll("}\n"),
                .loop => {
                    try w.print("for (;;) {{ L{d}:;\n", .{nloops});
                    try loops.append(s.a, nloops);
                    nloops += 1;
                    depth += 1;
                },
                .repeat => |up| try w.print("goto L{d};\n", .{loops.items[loops.items.len - 1 - up]}),
                .endloop => {
                    try w.writeAll("break; }\n");
                    _ = loops.pop();
                },
                .c => |x| {
                    const text = x.sring.ptr[0..x.sring.len];
                    if (g.isVoid(v.regs.items[x.d])) try w.print("{s};\n", .{text}) else {
                        try g.setStart(w, v, slots.get(x.d));
                        try w.print("({s})", .{text});
                        try g.setEnd(w, v, slots.get(x.d));
                    }
                },
            }
        }
        if (external) for (v.regs.items, 0..) |t, k| {
            if (slots.regs[k].persistent != 0 and slots.get(@intCast(k)) == k and !g.isVoid(t) and try s.size(t) != 0)
                try w.print("#undef r{d}\n", .{k});
        };
    }
};

/// s as it goes in a C string literal
fn cString(w: *Writer, s: []const u8) Writer.Error!void {
    for (s) |ch| switch (ch) {
        '"' => try w.writeAll("\\\""),
        '\\' => try w.writeAll("\\\\"),
        else => if (ch < 32 or ch > 126) try w.print("\\{o:0>3}", .{ch}) else try w.writeByte(ch),
    };
}

/// marks where C's own lines start again after a function's #lines:
/// emit makes it a #line once it knows which line it's on
const c_lines_again = "\x01\n";

/// the C text of a known value to print, as the program prints it
fn printValue(s: *State, v: Val, w: *Writer) Error!void {
    var t: Writer.Allocating = .init(s.a);
    try t.writer.print("{f}", .{fmt.fmtV(s, v)});
    try w.writeAll("  puts(\"");
    for (t.written()) |ch| switch (ch) {
        '"' => try w.writeAll("\\\""),
        '\\' => try w.writeAll("\\\\"),
        '\n' => try w.writeAll("\\n"),
        else => if (ch < 32 or ch > 126) try w.print("\\{o:0>3}", .{ch}) else try w.writeByte(ch),
    };
    try w.writeAll("\");\n");
}

/// an @extern's version: external, under its name
fn externName(s: *State, id: u32) ?[]const u8 {
    for (s.externs.items) |e| if (e.ver.id == id) return e.name;
    return null;
}

/// c_name: the C file's name, for #line back to its own lines
pub fn emit(s: *State, w: *Writer, reuse: bool) Error!void {
    var g: Gen = .{ .reuse = reuse, .s = s, .decls = .init(s.a) };
    var funcs: Writer.Allocating = .init(s.a);
    const fw = &funcs.writer;
    var protos: Writer.Allocating = .init(s.a);
    for (s.versions.items) |v| {
        if (!v.done or v == s.init) continue;
        const ext = externName(s, v.id);
        const sig = try g.signature(v, try g.fnName(v.id));
        const linkage = if (ext == null) "static " else "";
        try protos.writer.print("{s}{s};\n", .{ linkage, sig });
        try fw.print("{s}{s} {{\n", .{ linkage, sig });
        try g.body(v, fw);
        try fw.writeAll("}\n" ++ c_lines_again);
    }
    try fw.print("static {s} {{\n", .{try g.signature(s.init, "cshl_init")});
    try g.body(s.init, fw);
    try fw.writeAll("}\n" ++ c_lines_again);

    // a file that gives nothing has no main: what it has is its @externs
    if (s.hasProgram()) {
        try fw.writeAll("int main(int argc, char **argv) {\n  (void)argc; (void)argv;\n");
        const p = s.program.?;
        if (s.main) |m| {
            if (s.main_self) {
                try fw.print("  return f{d}(cshl_init(){s});\n}}\n", .{ m.id, if (s.main_args) ", argc, (void *)argv" else "" });
            } else try fw.print("  cshl_init();\n  return f{d}({s});\n}}\n", .{ m.id, if (s.main_args) "argc, (void *)argv" else "" });
        } else {
            // the top level is compile time: what it gives is its value, printed
            try fw.writeAll("  cshl_init();\n");
            try printValue(s, p, fw);
            try fw.writeAll("  return 0;\n}\n");
        }
    }

    var head: Writer.Allocating = .init(s.a);
    const hw = &head.writer;
    try hw.writeAll("#include <string.h>\n#include <stdio.h>\n");
    // memcpy where one side is volatile: each access happens, as wide as the
    // value when it's a machine word's size (a hardware register is read and
    // written whole)
    try hw.writeAll(
        \\static inline void cshl_vcpy(volatile void *d, const volatile void *s, size_t n) {
        \\  switch (n) {
        \\  case 1: *(volatile unsigned char *)d = *(const volatile unsigned char *)s; return;
        \\  case 2: *(volatile unsigned short *)d = *(const volatile unsigned short *)s; return;
        \\  case 4: *(volatile unsigned int *)d = *(const volatile unsigned int *)s; return;
        \\  case 8: *(volatile unsigned long long *)d = *(const volatile unsigned long long *)s; return;
        \\  }
        \\  volatile unsigned char *dd = d;
        \\  const volatile unsigned char *ss = s;
        \\  while (n--) *dd++ = *ss++;
        \\}
        \\
    );
    for (s.includes.items) |inc| {
        if (inc.len > 0 and (inc[0] == '<' or inc[0] == '"')) try hw.print("#include {s}\n", .{inc}) else try hw.print("#include \"{s}\"\n", .{inc});
    }
    // rom as words, so a word can hold an address in rom: cshl_rom + target
    const ws = @sizeOf(usize);
    const nwords = @max(std.mem.alignForward(usize, s.rom.items.len, ws) / ws, 1);
    var relocs: std.AutoHashMapUnmanaged(u64, u64) = .empty;
    defer relocs.deinit(s.a);
    for (s.rom_relocs.items) |r| try relocs.put(s.a, r.at, r.target);
    try hw.print("typedef union {{ unsigned char b[{d}]; const void *p; }} cshl_rom_word;\n", .{ws});
    try hw.print("static const cshl_rom_word cshl_rom_w[{d}] __attribute__((aligned(16))) = {{", .{nwords});
    for (0..nwords) |k| {
        if (k != 0) try hw.writeAll(",");
        if (relocs.get(k * ws)) |t| {
            try hw.print("{{.p = (const unsigned char *)cshl_rom_w + {d}}}", .{t});
            continue;
        }
        try hw.writeAll("{.b = {");
        for (0..ws) |j| {
            const i = k * ws + j;
            try hw.print("{s}{d}", .{ if (j == 0) "" else ",", if (i < s.rom.items.len) s.rom.items[i] else 0 });
        }
        try hw.writeAll("}}");
    }
    try hw.writeAll("};\n#define cshl_rom ((const unsigned char *)cshl_rom_w)\n");
    try hw.writeAll(g.decls.written());
    try hw.writeAll(protos.written());
    try w.writeAll(head.written());
    // the functions, each followed by its C lines' own numbers again
    var line: usize = std.mem.count(u8, head.written(), "\n") + 1;
    var it = std.mem.splitScalar(u8, funcs.written(), '\n');
    var first = true;
    while (it.next()) |l| {
        if (!first) try w.writeByte('\n');
        if (!first) line += 1;
        first = false;
        if (!(l.len == 1 and l[0] == 1)) try w.writeAll(l);
    }
}
