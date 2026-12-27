//! The machine: evaluates cshl. Every value is a handle (Val) that's either
//! known (bytes the compiler owns) or runtime (a register of the function
//! version being lowered). Operations on known values run here; operations on
//! a runtime value emit IR into its version. Compile-time code runs on an
//! explicit frame stack, never the compiler's own.
const std = @import("std");
const Allocator = std.mem.Allocator;
const List = std.ArrayList;
const astm = @import("ast.zig");
const Ast = astm.Ast;
const SrcRef = astm.SrcRef;
/// where IR made before any code is lowered is: nowhere, in no file
const nowhere_file: astm.FileItem = .{ .memory = .empty };
const nowhere: SrcRef = .{ .src = &nowhere_file, .off = 0, .len = 0 };
const FileItem = astm.FileItem;
const parse = @import("parse.zig");
const types = @import("types.zig");
const Type = types.Type;
const TypeIdx = types.TypeIdx;
const TypeMap = types.TypeMap;
const Decor = types.Decor;
const B = types.BuiltinTypes;
const ops = @import("ops.zig");
const builtins = @import("builtins.zig");
const call = @import("call.zig");
const quote = @import("quote.zig");
const fmt = @import("fmt.zig");
const irm = @import("ir.zig");
const cinfo = @import("cinfo.zig");
const IrNode = irm.IrNode;
const Reg = IrNode.Reg;
const cir = irm.c;
const BigConst = std.math.big.int.Const;
const BigM = std.math.big.int.Managed;

pub const Error = error{ CompileError, OutOfMemory };

pub const Diag = struct {
    msg: []const u8 = "",
    at: ?SrcRef = null,
    /// the calls that led there, innermost first
    trace: []const SrcRef = &.{},
};

/// A value: known bytes, or a register of a runtime function version. `ind`
/// registers hold a pointer to the value.
pub const Val = struct {
    T: Type,
    loc: Loc,
    pub const Loc = union(enum) {
        mem: [*]u8,
        reg: RReg,
    };
};
pub const RReg = struct { ver: *Version, r: Reg, ind: bool };
/// a register typed by a result still being worked out; a function pointer
/// to the version, or what a call of it gave
pub const PendingReg = struct { ver: *Version, r: Reg, fnptr: bool };

/// a cached call: what it gave, and what it was given
pub const Cached = struct { val: Val, args: []const Val };

pub const Function = struct {
    id: u32,
    params: []const Ast,
    ret: Ast,
    body: Ast,
    scope: *Scope,
    loc: ?SrcRef,
    /// where it's defined as it was written: through the macros that made it
    def_at: ?SrcRef = null,
    /// its parameters', result's and body's text, once it's needed
    span: ?Span = null,
    /// when it was made: an @unbind after this doesn't hide a name from it
    seq: u64 = 0,
    cache: std.StringHashMapUnmanaged(Cached) = .empty,
    versions: std.StringHashMapUnmanaged(*Version) = .empty,
};

/// A runtime function: its IR and the type of each register.
pub const Extern = struct { name: []const u8, ver: *Version };

pub const Version = struct {
    id: u32,
    func: ?*Function,
    args: []const Type,
    ret: Type,
    /// each node with where in the source the code it came from is written
    ir: List(irm.Ir) = .empty,
    regs: List(Type) = .empty,
    done: bool = false,
    loops: u32 = 0,
    /// an inlined call's own: a function of its own, whose code goes where
    /// it's called, into base's
    base: ?*Version = null,
    /// an @any() result's: the type its result has until its body gives it,
    /// as @this() is a struct's before its block is done
    pending: ?TypeIdx = null,
    /// registers that have that type, where they are: they get the real one
    pending_regs: List(PendingReg) = .empty,
    /// the result as the function gives it: the real type, & for a reference
    given: ?Type = null,
    /// a compile-time result: what each call of it gives
    ct_result: ?Val = null,
    /// where its code and registers are
    pub fn body(v: *Version) *Version {
        return v.base orelse v;
    }
};

pub const Scope = struct {
    parent: ?*Scope,
    names: std.StringArrayHashMapUnmanaged(?Val) = .empty,
    kind: Kind,
    this: ?TypeIdx = null,
    ret: ?Type = null,
    dir: []const u8,
    /// a function's scope: when the function was made
    seen: ?u64 = null,
    /// names @unbind hid here, when, and what they were
    hidden: std.StringHashMapUnmanaged(struct { seq: u64, val: Val }) = .empty,
    /// a struct's block: the storage it makes, compile-time memory from
    /// alloc on and body's registers from regs on. its fields are views of that
    own: ?struct { alloc: u64, body: ?*Version, regs: usize } = null,
    pub const Kind = enum { root, file, block, func, structure };
};

pub const Arg = union(enum) { ast: Ast, val: Val };

pub const Tag = enum { eval, bargs, call, block, ifs, loop, quote, strct, file, compiles, apply, method, ccall, root_done };

/// Time per interpreter step, by frame, by builtin, and by the function the
/// step is in (the innermost call on the stack), for --profile.
pub const Prof = struct {
    const ntags = @typeInfo(Tag).@"enum".field_names.len;
    const nbs = @typeInfo(B).@"enum".field_names.len;
    steps: u64 = 0,
    total_ns: u64 = 0,
    tag_ns: [ntags]u64 = @splat(0),
    tag_n: [ntags]u64 = @splat(0),
    b_ns: [nbs]u64 = @splat(0),
    b_n: [nbs]u64 = @splat(0),
    fn_ns: std.AutoArrayHashMapUnmanaged(*Function, struct { ns: u64 = 0, n: u64 = 0 }) = .empty,
    top_ns: u64 = 0,
    /// calls started, by how they run, and compile-time calls the cache answered
    modes: [5]u64 = @splat(0),
    ct_hits: u64 = 0,

    pub fn report(p: *Prof, s: *State, w: *std.Io.Writer) !void {
        const ms = struct {
            fn f(ns: u64) f64 {
                return @as(f64, @floatFromInt(ns)) / 1e6;
            }
        }.f;
        try w.print("evaluator: {d} steps, {d:.1} ms\n\nby frame:\n", .{ p.steps, ms(p.total_ns) });
        inline for (@typeInfo(Tag).@"enum".field_names, 0..) |fname, k| if (p.tag_n[k] != 0)
            try w.print("  {s:<10} {d:>9.1} ms {d:>10} steps\n", .{ fname, ms(p.tag_ns[k]), p.tag_n[k] });
        try w.print("\ncalls: macro {d}, inline {d}, compile-time {d} ({d} cached), interpreted {d}, runtime {d}\n", .{ p.modes[0], p.modes[1], p.modes[2], p.ct_hits, p.modes[3], p.modes[4] });
        // the builtins and functions that took the most
        const Row = struct { name: []const u8, ns: u64, n: u64 };
        var rows: std.ArrayList(Row) = .empty;
        inline for (@typeInfo(B).@"enum".field_names, 0..) |fname, k| if (p.b_n[k] != 0)
            try rows.append(s.a, .{ .name = fname, .ns = p.b_ns[k], .n = p.b_n[k] });
        const lt = struct {
            fn f(_: void, x: Row, y: Row) bool {
                return x.ns > y.ns;
            }
        }.f;
        std.mem.sort(Row, rows.items, {}, lt);
        try w.print("\nbuiltins (steps that start or run one):\n", .{});
        for (rows.items[0..@min(rows.items.len, 15)]) |r| try w.print("  @{s:<14} {d:>9.1} ms {d:>10}\n", .{ r.name, ms(r.ns), r.n });
        rows.clearRetainingCapacity();
        var it = p.fn_ns.iterator();
        while (it.next()) |e| {
            const func = e.key_ptr.*;
            const name = if (func.def_at orelse func.loc) |at| switch (at.src.*) {
                .disk => |d| try std.fmt.allocPrint(s.a, "{s}:{d}", .{ std.fs.path.basename(d.filename), std.mem.count(u8, d.content[0..at.off], "\n") + 1 }),
                .memory => "<macro-made>",
            } else "<?>";
            try rows.append(s.a, .{ .name = name, .ns = e.value_ptr.ns, .n = e.value_ptr.n });
        }
        std.mem.sort(Row, rows.items, {}, lt);
        try w.print("\nby function (steps whose innermost call is it), top level {d:.1} ms:\n", .{ms(p.top_ns)});
        for (rows.items[0..@min(rows.items.len, 25)]) |r| try w.print("  {s:<28} {d:>9.1} ms {d:>10} steps\n", .{ r.name, ms(r.ns), r.n });
    }
};

pub const CallSt = struct {
    func: *Function,
    args: []const Arg,
    callee: *Scope,
    caller: *Scope,
    ccx: ?*Version,
    pi: usize = 0,
    ptypes: List(Type) = .empty,
    pvals: List(Val) = .empty,
    R: Type = undefined,
    mode: enum { macro, inl, ct, interp, ver } = .inl,
    /// made into this function pointer type, not called
    sig: ?Type = null,
    /// the root file's program: C main's signature
    program: bool = false,
    outline: bool = false,
    key: []const u8 = "",
    ver: ?*Version = null,
    vscope: ?*Scope = null,
    made: usize = 0,
    /// an argument that was a runtime value as it was given, before its
    /// parameter's type converted it
    runtime_arg: ?SrcRef = null,
    /// a @var() parameter's element type, and what it has taken so far
    rest: ?Type = null,
    rest_items: List(Ast) = .empty,
};
pub const BlockSt = struct {
    items: []const Ast,
    i: usize = 0,
    defers: List(Ast) = .empty,
    di: usize = 0,
    in_defers: bool = false,
    yielded: ?Val = null,
    unwinding: bool = false,
    serial: u32 = 0,
    /// a runtime @repeat's leaving: once these defers are lowered, the
    /// repeat (how many loops out) is emitted
    repeat: ?u32 = null,
};
pub const IfSt = struct { args: []const Ast, cond: Reg = 0, res: ?Val = null, then_void: bool = false };
pub const LoopSt = struct { serial: u32, res: ?Val = null };
pub const QuoteSt = struct {
    root: Ast,
    jobs: List(*const Ast) = .empty,
    results: std.AutoHashMapUnmanaged(*const Ast, Ast) = .empty,
    k: usize = 0,
};
pub const StructSt = struct { idx: TypeIdx, items: []const Ast, i: usize = 0, construct: bool = false };
/// a struct's block, kept when a field is made at runtime: x() runs it again
pub const StructSrc = struct { items: []const Ast, scope: *Scope, runtime: bool };
pub const FileSt = struct { path: []const u8, items: []const Ast, i: usize = 0 };
/// @compiles, and @typeof: what's evaluated leaves no runtime code
pub const CompSt = struct { ir_len: usize, regs_len: usize, loops: u32, arg: Ast, typeof: bool = false };
pub const ApplySt = struct { f: Val, items: []const Ast, out: List(Ast) = .empty, k: usize = 1 };
pub const BargsSt = struct { b: B, args: []const Ast, syntax: u32 = 0, k: usize = 0 };
pub const MethodSt = struct { name: []const u8, args: []const Ast };
/// a call through a @fnptr: args are what's evaluated first
pub const CcallSt = struct { args: []const Ast, k: usize = 0, fp: Val };

pub const P = union(enum) {
    none,
    call: *CallSt,
    blk: *BlockSt,
    ifs: *IfSt,
    loop: *LoopSt,
    quote: *QuoteSt,
    strct: *StructSt,
    file: *FileSt,
    comp: *CompSt,
    apply: *ApplySt,
    bargs: *BargsSt,
    method: *MethodSt,
    ccall: *CcallSt,
};

/// what the expressions written in one file gave, by where they are: the
/// last time each was worked out, and how many times it was
pub const Seen = struct {
    path: []const u8,
    file: ?*const astm.FileItem = null,
    recs: std.AutoArrayHashMapUnmanaged(u64, Rec) = .empty,
    /// a name's own value is what it shows: macro-made code whose only
    /// written part is that name doesn't take its place
    pub const Rec = struct { T: Type, bytes: ?[]const u8, n: u32, leaf: bool };
    pub fn startOf(key: u64) u32 {
        return @intCast(key >> 32);
    }
    pub fn endOf(key: u64) u32 {
        return @truncate(key);
    }
    fn inFile(self: *Seen, x: SrcRef) bool {
        if (self.file) |f| return f == x.src;
        if (x.src.* != .disk or !std.mem.eql(u8, x.src.disk.filename, self.path)) return false;
        self.file = x.src;
        return true;
    }
    fn extent(self: *Seen, node: Ast, lo: *u32, hi: *u32) void {
        switch (node) {
            .nil, .str, .num, .id => |x| if (self.inFile(x)) {
                lo.* = @min(lo.*, x.off);
                hi.* = @max(hi.*, x.off + x.len);
            },
            .call => |items| for (items) |it| self.extent(it, lo, hi),
        }
    }
};

pub const Frame = struct {
    tag: Tag,
    node: Ast,
    scope: *Scope,
    cx: ?*Version,
    step: u32 = 0,
    base: u32,
    p: P = .none,
    /// a macro call's frame, once it's evaluating what the macro gave: the
    /// call as it was written, so code the macro wrote is put there
    site: ?Span = null,
    /// a method call's receiver name: unbound when the call is done
    unbind: ?struct { scope: *Scope, name: []const u8 } = null,
};

/// the text a node was written as: in each file its leaves are in, from
/// the first to the end of the last. A macro's template can hold what was
/// given to it, written somewhere else
pub const Span = struct {
    ranges: []const Range,
    pub const Range = struct { src: *const astm.FileItem, start: u32, end: u32 };
    pub fn of(a: Allocator, node: Ast) Error!?Span {
        var l: List(Range) = .empty;
        try widen(a, &l, node);
        if (l.items.len == 0) return null;
        return .{ .ranges = l.items };
    }
    fn widen(a: Allocator, l: *List(Range), node: Ast) Error!void {
        switch (node) {
            .nil, .str, .num, .id => |x| {
                for (l.items) |*r| if (r.src == x.src) {
                    r.start = @min(r.start, x.off);
                    r.end = @max(r.end, x.off + x.len);
                    return;
                };
                try l.append(a, .{ .src = x.src, .start = x.off, .end = x.off + x.len });
            },
            .call => |items| for (items) |it| try widen(a, l, it),
        }
    }
    /// where the call is: where its first leaf's file has it
    pub fn at(self: Span) SrcRef {
        const r = self.ranges[0];
        return .{ .src = r.src, .off = r.start, .len = r.end - r.start };
    }
    fn has(self: Span, x: SrcRef) bool {
        for (self.ranges) |r| if (r.src == x.src) return x.off >= r.start and x.off < r.end;
        return false;
    }
};

/// whether s is a function's: blocks inside one are, a struct's or a
/// file's names aren't
fn inFunction(s: *Scope) bool {
    var it: ?*Scope = s;
    while (it) |x| : (it = x.parent) switch (x.kind) {
        .block => continue,
        .func => return true,
        .root, .file, .structure => return false,
    };
    return false;
}

pub const FileEntry = union(enum) { busy, done: Val };

pub const RomReloc = struct { at: u64, target: u64 };
/// a constant in rom holding addresses: placed once compiling is done
pub const Pending = struct { off: u64, t: Type, at: ?SrcRef };
/// a block of compile-time memory; seq orders when blocks were made
pub const Alloc = struct { base: usize, len: usize, seq: u64, alignment: u16 = 1, type: ?Type = null };

/// Compile-time memory is handed out in pages, and a page table says what's
/// in each, as an MMU's does: what block an address is in is a lookup and some
/// arithmetic, not a search. A small block is a slot in a page of slots of one
/// size; a big one has pages to itself, which all point at its record.
pub const page_size = 4096;
const page_shift = std.math.log2_int(usize, page_size);
/// slot sizes: 16 at least, so every block is 16-aligned
const slot_sizes = [_]u32{ 16, 32, 64, 128, 256, 512, 1024, 2048 };
/// pages are cut from chunks this many pages long
const chunk_pages = 64;
pub const SlotPage = struct { base: usize, slot: u32, used: u32 = 0, blocks: []Alloc };
pub const Page = union(enum) { slots: *SlotPage, big: *Alloc };

pub const State = struct {
    a: Allocator,
    io: std.Io,
    types: TypeMap = .empty,
    decors: types.DecorMap = .empty,
    interned: std.StringHashMapUnmanaged(TypeIdx) = .empty,
    functions: List(*Function) = .empty,
    versions: List(*Version) = .empty,
    rom: List(u8) = .empty,
    /// rom words that hold an address in rom: cshl_rom + target
    rom_relocs: List(RomReloc) = .empty,
    /// a constant's bytes -> where they are in rom: each one is there once
    rom_consts: std.StringHashMapUnmanaged(u64) = .empty,
    /// compile-time memory's page table, by page number (address >> page_shift),
    /// so an address can be traced to the block it points into
    pages: std.AutoHashMapUnmanaged(usize, Page) = .empty,
    /// the page being filled, for each slot size
    slot_pages: [slot_sizes.len]?*SlotPage = @splat(null),
    /// the rest of the current chunk, which pages are cut from
    chunk_next: usize = 0,
    chunk_end: usize = 0,
    alloc_seq: u64 = 0,
    frames: List(Frame) = .empty,
    /// the last place emitted IR was written: a node after it in the same place shares it
    last_loc: ?*const SrcRef = null,
    vals: List(Val) = .empty,
    root: *Scope = undefined,
    files: std.StringHashMapUnmanaged(FileEntry) = .empty,
    /// a file's text by its whole path, read in place of what's on disk: an
    /// editor's unsaved buffers
    sources: std.StringHashMapUnmanaged([]const u8) = .empty,
    includes: List([]const u8) = .empty,
    /// what the includes declare: C types, for @c(type, X) and @opaqueType
    cinfo: cinfo.CInfo = .{},
    /// the zig whose `zig cc` compiles the C
    zig: []const u8 = "zig",
    wherefrom: std.AutoHashMapUnmanaged(TypeIdx, u32) = .empty,
    /// structs whose blocks are running, and their scopes
    building: std.AutoHashMapUnmanaged(TypeIdx, *Scope) = .empty,
    /// structs with fields made at runtime
    rt_structs: std.AutoHashMapUnmanaged(TypeIdx, StructSrc) = .empty,
    /// registers holding a compile-time typed value: constants by type, not
    /// by happening to be known
    ct_regs: std.AutoHashMapUnmanaged(struct { body: *Version, r: Reg }, void) = .empty,
    /// @any() results still being worked out, and whose
    pending: std.AutoHashMapUnmanaged(TypeIdx, *Version) = .empty,
    whendone: List(struct { node: Ast, scope: *Scope }) = .empty,
    /// for errors: the first name each struct and function was bound to,
    /// and where each struct was written
    fn_names: std.AutoHashMapUnmanaged(u32, []const u8) = .empty,
    struct_at: std.AutoHashMapUnmanaged(TypeIdx, SrcRef) = .empty,
    /// constants in rom whose addresses are placed once compiling is done:
    /// what they point at is put in rom as it is then
    rom_pending: List(Pending) = .empty,
    /// a compile-time block -> where its copy is in rom: one copy, one address
    rom_placed: std.AutoHashMapUnmanaged(usize, u64) = .empty,
    diag: Diag = .{},
    /// what @log was given, where, and how it got there: one each time it ran
    logs: List(Diag) = .empty,
    /// whether @log prints as it runs, too: ccshl's, not cshl-lsp's
    print_logs: bool = true,
    /// for the language server: what each expression in one file gave
    seen: ?*Seen = null,
    /// --profile: where the evaluator's time goes
    prof: ?*Prof = null,
    serial: u32 = 0,
    /// orders functions being made and names being unbound
    seq: u64 = 0,
    init: *Version = undefined,
    plain_decor: types.DecorIdx = 0,
    unwind: ?u32 = null,
    /// what the root file gives
    program: ?Val = null,
    /// the program's function, if it gives one
    main: ?*Version = null,
    main_args: bool = false,
    /// the program is a callable: init gives it, and main passes it on
    main_self: bool = false,
    /// @extern's functions: each version, emitted external under its name
    externs: List(Extern) = .empty,

    pub fn create(a: Allocator, io: std.Io) Error!*State {
        const s = try a.create(State);
        s.* = .{ .a = a, .io = io };
        s.plain_decor = try s.decors.getOrSet(a, &.{.{}});
        s.root = try s.newScope(null, .root, ".");
        const opnames = [_]struct { []const u8, B }{
            .{ "+", .@"+" },     .{ "-", .@"-" },       .{ "*", .@"*" },   .{ "/", .@"/" },
            .{ "%", .@"%" },     .{ "==", .@"==" },     .{ "!=", .@"!=" }, .{ "<", .@"<" },
            .{ ">", .@">" },     .{ "<=", .@"<=" },     .{ ">=", .@">=" }, .{ "<=>", .@"<=>" },
            .{ "and", .@"and" }, .{ "or", .@"or" },     .{ "xor", .xor },  .{ "band", .band },
            .{ "bor", .bor },    .{ "bxor", .bxor },    .{ "shl", .shl },  .{ "shr", .shr },
            .{ "as", .as },      .{ "=", .@"=" },       .{ ".", .@"." },   .{ ":", .@":" },
            .{ "{}", .@"{}" },   .{ "[]", .unfold },
        };
        for (opnames) |o| try s.root.names.put(a, o[0], try s.builtinVal(o[1]));
        s.init = try s.newVersion(null, &.{}, s.mk(.void));
        return s;
    }

    // ------------------------------------------------------------ errors

    pub fn fail(self: *State, at: ?SrcRef, comptime f: []const u8, args: anytype) Error {
        self.diag = .{ .msg = std.fmt.allocPrint(self.a, f, args) catch "out of memory", .at = at, .trace = self.trace(at) };
        return error.CompileError;
    }
    /// where each call on the stack was made, innermost first, each once
    /// where each call on the stack was made, innermost first, each once;
    /// and where a file's own code ran into another's (a macro's expansion
    /// is the macro's file's code, run in the statement that used it)
    pub fn trace(self: *State, at: ?SrcRef) []const SrcRef {
        var r: List(SrcRef) = .empty;
        var last: ?*const astm.FileItem = if (at) |x| x.src else null;
        var k = self.frames.items.len;
        while (k > 0) {
            k -= 1;
            const f = self.frames.items[k];
            const src = switch (f.tag) {
                .call, .apply, .method, .ccall => srcOf(f.node) orelse continue,
                .block => blk: {
                    const st = f.p.blk;
                    if (st.in_defers or st.i == 0) continue;
                    const x = srcOf(st.items[st.i - 1]) orelse continue;
                    if (last != null and last.? == x.src) continue;
                    break :blk x;
                },
                else => continue,
            };
            if (src.src.* != .disk or std.mem.startsWith(u8, src.src.disk.filename, "<")) continue;
            if (at) |x| if (x.src == src.src and x.off == src.off) continue;
            for (r.items) |y| {
                if (y.src == src.src and y.off == src.off) break;
            } else r.append(self.a, src) catch break;
            last = src.src;
        }
        return r.items;
    }
    pub fn failN(self: *State, node: Ast, comptime f: []const u8, args: anytype) Error {
        return self.fail(srcOf(node), f, args);
    }
    pub fn srcOf(node: Ast) ?SrcRef {
        return switch (node) {
            .nil, .str, .num, .id => |r| r,
            .call => |items| for (items) |it| {
                if (srcOf(it)) |r| break r;
            } else null,
        };
    }
    pub fn here(self: *State, i: usize) ?SrcRef {
        return srcOf(self.frames.items[i].node);
    }

    // ------------------------------------------------------------ types

    pub fn mk(self: *State, raw: TypeIdx) Type {
        return .{ .raw = raw, .decorators = .{ .@"comptime" = false, .@"&" = false, .decor = self.plain_decor } };
    }
    pub fn levels(self: *State, t: Type) []const Decor {
        return self.decors.asSlice(t.decorators.decor);
    }
    pub fn withLevels(self: *State, t: Type, lv: []const Decor) Error!Type {
        var r = t;
        r.decorators.decor = try self.decors.getOrSet(self.a, lv);
        return r;
    }
    /// t as a part of what has c's own-level qualifiers: a member or item
    /// of something const or volatile is too, as in C
    pub fn partOf(self: *State, c: Type, t: Type) Error!Type {
        const q = self.levels(c)[0];
        if (!q.@"const" and !q.@"volatile") return t;
        const lv = self.levels(t);
        if ((lv[0].@"const" or !q.@"const") and (lv[0].@"volatile" or !q.@"volatile")) return t;
        const n = try self.a.dupe(Decor, lv);
        n[0].@"const" = n[0].@"const" or q.@"const";
        n[0].@"volatile" = n[0].@"volatile" or q.@"volatile";
        return self.withLevels(t, n);
    }
    pub fn isPtr(self: *State, t: Type) bool {
        return self.levels(t).len > 1;
    }
    /// whether t is compile time, or leads to what is through its addresses
    pub fn reachesCt(self: *State, t: Type, depth: u8) Error!bool {
        if (self.isCt(t)) return true;
        // a type pointing back at itself: what's past here was looked at
        if (depth > 8) return false;
        if (self.isPtr(t)) return self.reachesCt(try self.pointee(t), depth + 1);
        if (self.entry(t)) |e| switch (e) {
            .arr => |a| return self.reachesCt(a.elem, depth + 1),
            .@"struct" => |ms| for (ms) |m| {
                if (m.storage) |storage| if (storage.type) |backing| {
                    if (try self.reachesCt(backing, depth + 1)) return true;
                };
                if (m.field and try self.reachesCt(m.type, depth + 1)) return true;
            },
            else => {},
        };
        return false;
    }
    pub fn pointee(self: *State, t: Type) Error!Type {
        const lv = self.levels(t);
        var r = try self.withLevels(t, lv[1..]);
        r.decorators.@"&" = false;
        r.decorators.@"comptime" = false;
        return r;
    }
    pub fn ptrTo(self: *State, t: Type) Error!Type {
        const lv = self.levels(t);
        const n = try self.a.alloc(Decor, lv.len + 1);
        n[0] = .{ .@"*" = .default };
        @memcpy(n[1..], lv);
        var r = try self.withLevels(t, n);
        r.decorators.@"&" = false;
        r.decorators.@"comptime" = false;
        return r;
    }
    pub fn deref(t: Type) Type {
        var r = t;
        r.decorators.@"&" = false;
        return r;
    }
    /// without what only says how a value is held: &, comptime, and the
    /// const/volatile of its own level
    pub fn unq(self: *State, t: Type) Error!Type {
        var r = deref(t);
        r.decorators.@"comptime" = false;
        const lv = self.levels(t);
        if (lv[0].@"const" or lv[0].@"volatile") {
            const n = try self.a.dupe(Decor, lv);
            n[0].@"const" = false;
            n[0].@"volatile" = false;
            r = try self.withLevels(r, n);
        }
        return r;
    }
    pub fn teq(a: Type, b: Type) bool {
        return a.raw == b.raw and a.decorators.@"comptime" == b.decorators.@"comptime" and
            a.decorators.@"&" == b.decorators.@"&" and a.decorators.rest == b.decorators.rest and a.decorators.decor == b.decorators.decor;
    }
    pub fn plainIs(self: *State, t: Type, raw: TypeIdx) bool {
        return teq(t, self.mk(raw));
    }
    /// only ever known while compiling
    pub fn isCt(self: *State, t: Type) bool {
        if (t.decorators.@"comptime") return true;
        if (t.raw.get_comptime() != null) return true;
        if (self.isPtr(t)) return false;
        // an array or struct holding what's only known while compiling is too
        if (self.entry(t)) |e| switch (e) {
            .arr => |a| return self.isCt(a.elem),
            .@"struct" => |ms| for (ms) |m| {
                if (m.storage) |storage| if (storage.type) |backing| {
                    if (self.isCt(backing)) return true;
                };
                if (m.field and self.isCt(m.type)) return true;
            },
            else => {},
        };
        return false;
    }
    /// the runtime type of a known compile-time value: itself, with the
    /// comptime taken off it and an array's items
    pub fn rtType(self: *State, t: Type) Error!Type {
        var r = t;
        if (r.raw.get_comptime() != null) return r;
        r.decorators.@"comptime" = false;
        if (!self.isPtr(r)) if (self.entry(r)) |e| if (e == .arr) {
            const elem = try self.rtType(e.arr.elem);
            if (!teq(elem, e.arr.elem)) {
                var a = try self.arrOf(e.arr.len, elem);
                a.decorators = r.decorators;
                return a;
            }
        };
        return r;
    }
    pub fn isUser(t: TypeIdx) bool {
        return @intFromEnum(t) > @intFromEnum(TypeIdx.Fn);
    }
    pub fn entry(self: *State, t: Type) ?TypeMap.Entry {
        if (self.isPtr(t) or !isUser(t.raw)) return null;
        return self.types.get(t.raw);
    }
    pub fn isStructT(self: *State, t: Type) bool {
        const e = self.entry(t) orelse return false;
        return e == .@"struct";
    }
    pub fn isArrT(self: *State, t: Type) bool {
        const e = self.entry(t) orelse return false;
        return e == .arr;
    }
    pub fn isCInt(self: *State, t: Type) bool {
        return !self.isPtr(t) and t.raw.get_cint() != null;
    }
    pub fn isFloat(self: *State, t: Type) bool {
        return !self.isPtr(t) and (t.raw == .float or t.raw == .lfloat);
    }
    /// a float at p, as the widest float
    pub fn readF(t: Type, p: [*]const u8) f64 {
        return switch (t.raw) {
            .float => @as(*align(1) const f32, @ptrCast(p)).*,
            .lfloat => @as(*align(1) const f64, @ptrCast(p)).*,
            else => unreachable,
        };
    }
    pub fn writeF(t: Type, p: [*]u8, x: f64) void {
        switch (t.raw) {
            .float => @as(*align(1) f32, @ptrCast(p)).* = @floatCast(x),
            .lfloat => @as(*align(1) f64, @ptrCast(p)).* = x,
            else => unreachable,
        }
    }
    pub fn isSigned(t: Type) bool {
        return switch (t.raw) {
            .schar, .sshort, .sint, .slong, .slonglong => true,
            else => false,
        };
    }
    pub fn layout(self: *State, t: Type) Error!types.Layout {
        if (self.isPtr(t)) return .of(*anyopaque);
        if (self.pending.contains(t.raw)) return self.fail(null, "{f} isn't known yet: the function is still being lowered, so this can't use it", .{fmt.fmtT(self, t)});
        if (t.raw == .bool) return .{ .size = 1, .alignment = 1 };
        return t.layout(&self.decors, &self.types) catch {
            // what C has the layout of: asked for now, then again
            if (try self.cLayout(t, 0)) if (t.layout(&self.decors, &self.types)) |l| return l else |_| {};
            return self.fail(null, "{f} has no layout", .{fmt.fmtT(self, t)});
        };
    }
    /// gives t, or what t is made of, the layout C has for it; whether any
    /// changed
    fn cLayout(self: *State, t: Type, depth: u8) Error!bool {
        if (depth > 16) return false;
        const e = self.entry(t) orelse return false;
        var changed = false;
        switch (e) {
            .@"opaque" => |n| if (try self.cinfo.layoutOf(self, n)) |l| {
                self.types.setLayout(t.raw, l);
                return true;
            },
            .arr => |a| changed = try self.cLayout(a.elem, depth + 1),
            .@"struct" => |ms| for (ms) |m| {
                if (m.field and try self.cLayout(m.type, depth + 1)) changed = true;
            },
            .fnptr => {},
        }
        if (changed) self.types.relayout(&self.decors, t.raw);
        return changed;
    }
    pub fn size(self: *State, t: Type) Error!usize {
        if (self.isCt(t) and t.raw.get_comptime() == null) {
            var u = t;
            u.decorators.@"comptime" = false;
            return (try self.layout(u)).size;
        }
        return (try self.layout(t)).size;
    }
    pub fn intern(self: *State, e: TypeMap.Entry) Error!TypeIdx {
        var key: List(u8) = .empty;
        switch (e) {
            .arr => |x| {
                try key.appendSlice(self.a, "a");
                try key.appendSlice(self.a, std.mem.asBytes(&x.len));
                try key.appendSlice(self.a, std.mem.asBytes(&x.elem));
            },
            .fnptr => |ts| {
                try key.appendSlice(self.a, "f");
                for (ts) |t| try key.appendSlice(self.a, std.mem.asBytes(&t));
            },
            .@"opaque" => |n| {
                try key.appendSlice(self.a, "o");
                try key.appendSlice(self.a, n);
            },
            .@"struct" => unreachable,
        }
        if (self.interned.get(key.items)) |t| return t;
        const t = try self.types.add(self.a, &self.decors, e);
        try self.interned.put(self.a, key.items, t);
        return t;
    }
    pub fn arrOf(self: *State, n: u64, elem: Type) Error!Type {
        return self.mk(try self.intern(.{ .arr = .{ .len = n, .elem = elem } }));
    }
    pub fn fnptrOf(self: *State, args: []const Type, ret: Type) Error!Type {
        const ts = try self.a.alloc(Type, args.len + 1);
        @memcpy(ts[0..args.len], args);
        ts[args.len] = ret;
        return self.mk(try self.intern(.{ .fnptr = ts }));
    }

    pub const Field = struct { off: usize, T: Type, m: *const TypeMap.StructMember, index: usize };
    pub fn member(self: *State, t: Type, name: []const u8) Error!?Field {
        const e = self.entry(t) orelse return null;
        // C's: what it's made of is C's to say
        if (e == .@"opaque") return self.cinfo.member(self, t, name, 0);
        if (e != .@"struct") return null;
        var off: usize = 0;
        for (e.@"struct", 0..) |*m, k| {
            const counts = m.field;
            var l: types.Layout = .{ .size = 0, .alignment = 1 };
            if (counts) {
                l = try self.layout(m.type);
                off = m.offset orelse std.mem.alignForward(usize, off, l.alignment);
            }
            if (std.mem.eql(u8, m.name, name)) return .{ .off = off, .T = m.type, .m = m, .index = k };
            if (counts) off += l.size;
        }
        return null;
    }
    pub fn memberAt(self: *State, t: Type, k: usize) Error!?Field {
        const e = self.entry(t) orelse return null;
        if (e == .@"opaque") return self.cinfo.member(self, t, null, k);
        if (e != .@"struct" or k >= e.@"struct".len) return null;
        return self.member(t, e.@"struct"[k].name);
    }

    // ------------------------------------------------------------ values

    pub fn mem(self: *State, n: usize) Error![*]u8 {
        return self.memTyped(n, 1, null);
    }
    /// n zeroed bytes of compile-time memory, in the page table
    fn memTyped(self: *State, n: usize, alignment: u16, t: ?Type) Error![*]u8 {
        var rec: Alloc = .{ .base = 0, .len = n, .seq = self.alloc_seq, .alignment = alignment, .type = t };
        self.alloc_seq += 1;
        const want = @max(n, 1);
        for (slot_sizes, 0..) |slot, c| {
            if (want > slot) continue;
            var sp = self.slot_pages[c];
            if (sp == null or sp.?.used == sp.?.blocks.len) {
                const base = try self.newPages(1);
                sp = try self.new(SlotPage, .{ .base = base, .slot = slot, .blocks = try self.a.alloc(Alloc, page_size / slot) });
                try self.pages.put(self.a, base >> page_shift, .{ .slots = sp.? });
                self.slot_pages[c] = sp;
            }
            const p = sp.?;
            rec.base = p.base + @as(usize, p.used) * slot;
            p.blocks[p.used] = rec;
            p.used += 1;
            return @ptrFromInt(rec.base);
        }
        const k = (want + page_size - 1) / page_size;
        rec.base = try self.newPages(k);
        const r = try self.new(Alloc, rec);
        for (0..k) |j| try self.pages.put(self.a, (rec.base >> page_shift) + j, .{ .big = r });
        return @ptrFromInt(rec.base);
    }
    /// k zeroed pages in a row, at a page-aligned address
    fn newPages(self: *State, k: usize) Error!usize {
        const n = k * page_size;
        if (k >= chunk_pages) {
            const m = try self.a.alignedAlloc(u8, comptime .fromByteUnits(page_size), n);
            @memset(m, 0);
            return @intFromPtr(m.ptr);
        }
        if (self.chunk_end - self.chunk_next < n) {
            const m = try self.a.alignedAlloc(u8, comptime .fromByteUnits(page_size), chunk_pages * page_size);
            @memset(m, 0);
            self.chunk_next = @intFromPtr(m.ptr);
            self.chunk_end = self.chunk_next + m.len;
        }
        const base = self.chunk_next;
        self.chunk_next += n;
        return base;
    }
    pub fn rd(comptime X: type, v: Val) *X {
        return @ptrCast(@alignCast(v.loc.mem));
    }
    pub fn newMem(self: *State, t: Type) Error!Val {
        const alignment = (try self.layout(t)).alignment;
        const bytes = try self.memTyped(try self.size(t), alignment, deref(t));
        return .{ .T = t, .loc = .{ .mem = bytes } };
    }
    pub fn of(self: *State, t: Type, comptime X: type, x: X) Error!Val {
        const v = try self.newMem(t);
        rd(X, v).* = x;
        return v;
    }
    pub fn voidVal(self: *State) Error!Val {
        return self.newMem(self.mk(.void));
    }
    pub fn typeVal(self: *State, t: Type) Error!Val {
        return self.of(self.mk(.type), Type, t);
    }
    pub fn boolVal(self: *State, b: bool) Error!Val {
        return self.of(self.mk(.bool), u8, @intFromBool(b));
    }
    /// a bool about what only exists while compiling: compile time itself
    pub fn ctBoolVal(self: *State, b: bool) Error!Val {
        var t = self.mk(.bool);
        t.decorators.@"comptime" = true;
        return self.of(t, u8, @intFromBool(b));
    }
    pub fn builtinVal(self: *State, b: B) Error!Val {
        return self.of(self.mk(.builtin), B, b);
    }
    pub fn astVal(self: *State, x: Ast) Error!Val {
        return self.of(self.mk(.ast), Ast, x);
    }
    pub fn intVal(self: *State, x: BigConst) Error!Val {
        return self.of(self.mk(.int), BigConst, x);
    }
    pub fn intOf(self: *State, x: anytype) Error!Val {
        var m = try BigM.init(self.a);
        try m.set(x);
        return self.intVal(m.toConst());
    }
    pub fn fnVal(self: *State, id: u32) Error!Val {
        return self.of(self.mk(.Fn), u32, id);
    }
    pub fn strType(self: *State, n: usize) Error!Type {
        var t = try self.arrOf(n, self.mk(.uchar));
        t.decorators.@"comptime" = true;
        return t;
    }
    pub fn strVal(self: *State, s: []const u8) Error!Val {
        const v = try self.newMem(try self.strType(s.len));
        @memcpy(v.loc.mem[0..s.len], s);
        return v;
    }
    /// what code running while compiling reads: in runtime code only
    /// compile-time values are, whatever a runtime one happens to be
    pub fn readNow(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error!void {
        if (cx != null and !self.isCt(v.T)) return self.fail(at, "this is a runtime value, and it's used while compiling", .{});
        std.debug.assert(v.loc == .mem);
    }
    /// the bytes of a string: an array of chars
    pub fn strOf(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error![]const u8 {
        const t = deref(v.T);
        const e = self.entry(t);
        if (e == null or e.? != .arr or (e.?.arr.elem.raw != .uchar and e.?.arr.elem.raw != .schar) or self.isPtr(e.?.arr.elem))
            return self.fail(at, "expected a string, got a {f}", .{fmt.fmtT(self, t)});
        try self.readNow(cx, v, at);
        return v.loc.mem[0..e.?.arr.len];
    }
    pub fn typeOf(self: *State, v: Val, at: ?SrcRef) Error!Type {
        if (!self.plainIs(deref(v.T), .type) and deref(v.T).raw != .type)
            return self.fail(at, "expected a type, got a {f}", .{fmt.fmtT(self, v.T)});
        return rd(Type, v).*;
    }
    pub fn astOf(self: *State, v: Val, at: ?SrcRef) Error!Ast {
        const r = deref(v.T).raw;
        if (r != .ast and r != .inlineast) return self.fail(at, "expected an ast, got a {f}", .{fmt.fmtT(self, v.T)});
        return rd(Ast, v).*;
    }
    pub fn boolOf(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error!bool {
        if (deref(v.T).raw != .bool or self.isPtr(v.T)) return self.fail(at, "expected a bool, got a {f}", .{fmt.fmtT(self, v.T)});
        try self.readNow(cx, v, at);
        return rd(u8, v).* != 0;
    }
    const zero_limbs = [_]std.math.big.Limb{0};
    /// a known int's value: zeroed storage, as an int that was never set
    /// has, is 0
    pub fn rdInt(v: Val) BigConst {
        const b = rd(BigConst, v).*;
        if (b.limbs.len == 0) return .{ .limbs = &zero_limbs, .positive = true };
        return b;
    }
    pub fn bigOf(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error!BigConst {
        const t = deref(v.T);
        if (t.raw == .int and !self.isPtr(t)) return rdInt(v);
        if (self.isCInt(t)) {
            try self.readNow(cx, v, at);
            var m = try BigM.init(self.a);
            try m.set(readC(t, v.loc.mem));
            return m.toConst();
        }
        return self.fail(at, "expected an integer, got a {f}", .{fmt.fmtT(self, t)});
    }
    pub fn usizeOf(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error!usize {
        const b = try self.bigOf(cx, v, at);
        return b.toInt(usize) catch self.fail(at, "{f} is out of range", .{b});
    }

    pub fn readC(t: Type, p: [*]const u8) i128 {
        return switch (t.raw) {
            .schar => @as(*const i8, @ptrCast(p)).*,
            .uchar => @as(*const u8, @ptrCast(p)).*,
            .sshort => @as(*align(1) const c_short, @ptrCast(p)).*,
            .ushort => @as(*align(1) const c_ushort, @ptrCast(p)).*,
            .sint => @as(*align(1) const c_int, @ptrCast(p)).*,
            .uint => @as(*align(1) const c_uint, @ptrCast(p)).*,
            .slong => @as(*align(1) const c_long, @ptrCast(p)).*,
            .ulong => @as(*align(1) const c_ulong, @ptrCast(p)).*,
            .slonglong => @as(*align(1) const c_longlong, @ptrCast(p)).*,
            .ulonglong => @as(*align(1) const c_ulonglong, @ptrCast(p)).*,
            .bool => @as(*const u8, @ptrCast(p)).*,
            else => unreachable,
        };
    }
    pub fn writeC(t: Type, p: [*]u8, x: i128) void {
        const u: u128 = @bitCast(x);
        switch (t.raw) {
            .schar, .uchar, .bool => p[0] = @truncate(u),
            .sshort, .ushort => @as(*align(1) u16, @ptrCast(p)).* = @truncate(u),
            .sint, .uint => @as(*align(1) u32, @ptrCast(p)).* = @truncate(u),
            .slong, .ulong => @as(*align(1) @Int(.unsigned, @bitSizeOf(c_long)), @ptrCast(p)).* = @truncate(u),
            .slonglong, .ulonglong => @as(*align(1) u64, @ptrCast(p)).* = @truncate(u),
            else => unreachable,
        }
    }
    pub fn fitsC(t: Type, x: i128) bool {
        const bits: u16 = switch (t.raw) {
            .schar, .uchar => 8,
            .sshort, .ushort => @bitSizeOf(c_short),
            .sint, .uint => @bitSizeOf(c_int),
            .slong, .ulong => @bitSizeOf(c_long),
            .slonglong, .ulonglong => 64,
            else => unreachable,
        };
        if (isSigned(t)) {
            const lim = @as(i128, 1) << @intCast(bits - 1);
            return x >= -lim and x < lim;
        }
        return x >= 0 and x < (@as(i128, 1) << @intCast(bits));
    }
    pub fn readPtr(v: Val) usize {
        return @as(*align(1) const usize, @ptrCast(v.loc.mem)).*;
    }

    // ------------------------------------------------------------ IR

    pub fn newVersion(self: *State, f: ?*Function, args: []const Type, ret: Type) Error!*Version {
        const v = try self.a.create(Version);
        v.* = .{ .id = @intCast(self.versions.items.len), .func = f, .args = args, .ret = ret };
        try self.versions.append(self.a, v);
        return v;
    }
    pub fn newReg(self: *State, ver: *Version, t: Type) Error!Reg {
        try ver.body().regs.append(self.a, deref(t));
        return @intCast(ver.body().regs.items.len - 1);
    }
    pub fn emit(self: *State, ver: *Version, n: IrNode) Error!void {
        try ver.body().ir.append(self.a, .{ .loc = try self.irLoc(ver), .node = n });
    }
    /// where the code being lowered is written: the innermost frame that's
    /// in a file on disk, a block by the statement it's at; code a macro
    /// wrote is where the macro was called, what was given to it is where
    /// it was written. Only ver's own frames: a function's code is its own
    fn irLoc(self: *State, ver: *Version) Error!*const SrcRef {
        var r = self.written(ver);
        // a function's code is in its own text, or where it's defined: what's
        // made for it from elsewhere (its arguments, conversions) is there
        if (ver.func) |func| {
            if (func.span == null) func.span = try Span.of(self.a, .{ .call = &.{ .{ .call = func.params }, func.ret, func.body } });
            if (r == null or func.span == null or !func.span.?.has(r.?)) r = func.def_at orelse r;
        }
        const x = r orelse return self.last_loc orelse &nowhere;
        if (self.last_loc) |l| if (l.src == x.src and l.off == x.off) return l;
        const p = try self.a.create(SrcRef);
        p.* = x;
        self.last_loc = p;
        return p;
    }
    /// where the innermost frame's code was written, as cx's: the innermost
    /// frame on disk, a block by the statement it's at; what a macro wrote is
    /// where the macro was called, what was given to it is where it was
    /// written. Only frames running as cx, up to the call that's making it
    fn written(self: *State, cx: ?*Version) ?SrcRef {
        var at: ?SrcRef = null;
        var k = self.frames.items.len;
        while (k > 0) {
            k -= 1;
            const f = self.frames.items[k];
            if (f.cx != cx) break;
            if (cx) |v| if (f.tag == .call) if (f.p.call.ver) |cv| if (cv == v) break;
            if (f.site) |s| if (at == null or !s.has(at.?)) {
                at = s.at();
            };
            if (at != null) continue;
            const r = if (f.tag == .block) blk: {
                const st = f.p.blk;
                // defers run last first: the one running is at di
                if (st.in_defers) {
                    if (st.di >= st.defers.items.len) continue;
                    break :blk srcOf(st.defers.items[st.di]) orelse continue;
                }
                if (st.i == 0 or st.i > st.items.len) continue;
                break :blk srcOf(st.items[st.i - 1]) orelse continue;
            } else srcOf(f.node) orelse continue;
            if (r.src.* != .disk or std.mem.startsWith(u8, r.src.disk.filename, "<")) continue;
            at = r;
        }
        return at;
    }
    pub fn regVal(ver: *Version, r: Reg, t: Type, ind: bool) Val {
        return .{ .T = t, .loc = .{ .reg = .{ .ver = ver, .r = r, .ind = ind } } };
    }
    /// a runtime value may only be used in the version it belongs to
    pub fn use(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error!void {
        if (v.loc != .reg) return;
        const x = cx orelse return self.fail(at, "a runtime value can't be used while compiling", .{});
        if (v.loc.reg.ver != x) return self.fail(at, "can't use a runtime value from outside it", .{});
    }
    /// bytes in rom, shared with every other constant that's the same bytes
    pub fn romConst(self: *State, bytes: []const u8) Error!u64 {
        if (self.rom_consts.get(bytes)) |off| return off;
        const off = try self.romOf(bytes);
        try self.rom_consts.put(self.a, try self.a.dupe(u8, bytes), off);
        return off;
    }
    pub fn romOf(self: *State, bytes: []const u8) Error!u64 {
        const off = std.mem.alignForward(usize, self.rom.items.len, 16);
        try self.rom.appendNTimes(self.a, 0, off - self.rom.items.len);
        try self.rom.appendSlice(self.a, bytes);
        return off;
    }
    /// the block of compile-time memory addr is in (or just past)
    pub fn allocOf(self: *State, addr: usize) ?Alloc {
        if (self.blockAt(addr)) |b| if (addr <= b.base + b.len) return b;
        // just past the end of one: in the page before, or the slot before
        if (addr != 0) if (self.blockAt(addr - 1)) |b| if (addr == b.base + b.len) return b;
        return null;
    }
    /// the block whose slot or pages addr is in
    fn blockAt(self: *State, addr: usize) ?Alloc {
        return switch (self.pages.get(addr >> page_shift) orelse return null) {
            .big => |r| r.*,
            .slots => |p| {
                const k = (addr - p.base) / p.slot;
                return if (k < p.used) p.blocks[k] else null;
            },
        };
    }
    /// whether a t holds an address
    pub fn holdsPtr(self: *State, t: Type) bool {
        if (self.isPtr(t)) return true;
        if (self.entry(t)) |e| switch (e) {
            .arr => |a| return self.holdsPtr(a.elem),
            .@"struct" => |ms| for (ms) |m| {
                if (m.storage) |storage| if (storage.type) |backing| {
                    if (self.holdsPtr(backing)) return true;
                };
                if (m.field and self.holdsPtr(m.type)) return true;
            },
            else => {},
        };
        return false;
    }
    /// bytes, a known t, in rom. the value is as it is now; what its
    /// addresses point at is put in rom once compiling is done, as it is then
    pub fn romValue(self: *State, bytes: []const u8, t: Type, at: ?SrcRef) Error!u64 {
        const top = try self.romOf(bytes);
        if (self.holdsPtr(t)) try self.rom_pending.append(self.a, .{ .off = top, .t = t, .at = at });
        return top;
    }
    /// the t at top in rom: what its addresses point at is put in rom too,
    /// and they point there
    pub fn romPlace(self: *State, top: u64, t: Type, at: ?SrcRef) Error!void {
        if (!self.holdsPtr(t)) return;
        const placed = &self.rom_placed;
        const Item = struct { off: u64, t: Type };
        var work: List(Item) = .empty;
        try work.append(self.a, .{ .off = top, .t = t });
        while (work.pop()) |w| {
            if (self.isPtr(w.t)) {
                const word: *align(1) usize = @ptrCast(self.rom.items[w.off..][0..@sizeOf(usize)]);
                const addr = word.*;
                if (addr == 0) continue;
                // an address that isn't compile-time memory is the running
                // program's (hardware, say): it stays the number it is
                const blk = self.allocOf(addr) orelse continue;
                if (w.off % @sizeOf(usize) != 0) return self.fail(at, "an address in rom has to be aligned", .{});
                const g = try placed.getOrPut(self.a, blk.base);
                if (!g.found_existing) {
                    const m: [*]const u8 = @ptrFromInt(blk.base);
                    g.value_ptr.* = try self.romOf(m[0..blk.len]);
                    // what's in the block, as the address's type says
                    var elem = try self.pointee(w.t);
                    if (self.entry(elem)) |e| if (e == .arr) {
                        elem = e.arr.elem;
                    };
                    const rt = try self.rtType(elem);
                    try self.checkRuntime(rt, at);
                    if (self.holdsPtr(rt)) {
                        const n = try self.size(rt);
                        if (n != 0) {
                            var k = (addr - blk.base) % n;
                            while (k + n <= blk.len) : (k += n)
                                try work.append(self.a, .{ .off = g.value_ptr.* + k, .t = rt });
                        }
                    }
                }
                word.* = 0;
                try self.rom_relocs.append(self.a, .{ .at = w.off, .target = g.value_ptr.* + (addr - blk.base) });
                continue;
            }
            const e = self.entry(w.t) orelse continue;
            switch (e) {
                .arr => |a| if (self.holdsPtr(a.elem)) {
                    const n = try self.size(a.elem);
                    for (0..a.len) |k| try work.append(self.a, .{ .off = w.off + k * n, .t = a.elem });
                },
                .@"struct" => |ms| for (ms) |m| {
                    if (m.storage) |storage| if (storage.type) |backing| {
                        if (self.holdsPtr(backing)) try work.append(self.a, .{ .off = w.off + storage.offset, .t = backing });
                    };
                    if (!m.field or !self.holdsPtr(m.type)) continue;
                    const fl = (try self.member(w.t, m.name)).?;
                    try work.append(self.a, .{ .off = w.off + fl.off, .t = m.type });
                },
                else => {},
            }
        }
    }
    /// puts what every constant's addresses point at in rom, as it is now:
    /// runtime code reading compile-time memory through an address sees
    /// it as it is once compiling is done
    pub fn placeAddresses(self: *State) Error!void {
        for (self.rom_pending.items) |x| try self.romPlace(x.off, x.t, x.at);
    }
    pub fn checkRuntime(self: *State, t: Type, at: ?SrcRef) Error!void {
        if (t.raw == .any) return self.fail(at, "@any() isn't a runtime type", .{});
        if (self.isCt(t)) return self.fail(at, "a {f} is only known while compiling: it can't be at runtime", .{fmt.fmtT(self, t)});
    }
    /// a register holding v's value
    pub fn materialize(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error!Reg {
        const ver = cx orelse return self.fail(at, "a runtime value can't be used while compiling", .{});
        const t = deref(v.T);
        switch (v.loc) {
            .reg => |r| {
                try self.use(cx, v, at);
                if (!r.ind) return r.r;
                const d = try self.newReg(ver, t);
                try self.emit(ver, .{ .mov = .{ .kind = cir.MOV_PV, .l = r.r, .r = d, .size = try self.size(t) } });
                return d;
            },
            .mem => |m| {
                // a known compile-time value is a constant at runtime
                const rt = try self.rtType(t);
                try self.checkRuntime(rt, at);
                const n = try self.size(rt);
                const d = try self.newReg(ver, rt);
                // a register @compiles rolled back is made again: as what it is now
                if (self.isCt(t)) try self.ct_regs.put(self.a, .{ .body = ver.body(), .r = d }, {}) else _ = self.ct_regs.remove(.{ .body = ver.body(), .r = d });
                if (n != 0) {
                    // read into a register, never written or pointed at: the
                    // same bytes are the same place. what holds an address
                    // (not null) is placed with what it points at
                    const plain = !self.holdsPtr(rt) or std.mem.allEqual(u8, m[0..n], 0);
                    const off = if (plain) try self.romConst(m[0..n]) else try self.romValue(m[0..n], rt, at);
                    try self.emit(ver, .{ .rom = .{ .d = d, .off = off } });
                }
                return d;
            },
        }
    }
    /// a register holding v's address
    pub fn addrOf(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error!Reg {
        const ver = cx orelse return self.fail(at, "a runtime value can't be used while compiling", .{});
        if (v.loc == .reg and v.loc.reg.ind) {
            try self.use(cx, v, at);
            return v.loc.reg.r;
        }
        const t = deref(v.T);
        // a void has no register in C: where it is is nowhere, a null pointer
        if (t.raw == .void and !self.isPtr(t))
            return self.castReg(ver, try self.constReg(ver, self.mk(.ulonglong), 0), try self.ptrTo(t));
        const r = try self.materialize(cx, v, at);
        const d = try self.newReg(ver, try self.ptrTo(t));
        try self.emit(ver, .{ .ldp = .{ .l = r, .d = d } });
        return d;
    }
    pub fn castReg(self: *State, ver: *Version, r: Reg, t: Type) Error!Reg {
        const d = try self.newReg(ver, t);
        try self.emit(ver, .{ .cast = .{ .l = r, .d = d } });
        return d;
    }
    pub fn constReg(self: *State, ver: *Version, t: Type, x: i128) Error!Reg {
        const v = try self.newMem(t);
        writeC(t, v.loc.mem, x);
        return self.materialize(ver, v, null);
    }
    /// the T at byte off inside v
    pub fn subVal(self: *State, cx: ?*Version, v: Val, off: usize, t: Type, at: ?SrcRef) Error!Val {
        var ft = try self.partOf(v.T, t);
        ft.decorators.@"&" = v.T.decorators.@"&";
        // a place in compile-time memory: the bytes there
        if (v.loc == .mem) return .{ .T = ft, .loc = .{ .mem = v.loc.mem + off } };
        const ver = cx orelse return self.fail(at, "a runtime value can't be used while compiling", .{});
        const p = try self.addrOf(cx, v, at);
        const pt = try self.ptrTo(deref(ft));
        if (off == 0) return regVal(ver, try self.castReg(ver, p, pt), ft, true);
        const bp = try self.castReg(ver, p, try self.ptrTo(self.mk(.uchar)));
        var ot = self.mk(.ulonglong);
        ot.decorators.@"comptime" = true;
        const o = try self.constReg(ver, ot, @intCast(off));
        const s = try self.newReg(ver, try self.ptrTo(self.mk(.uchar)));
        try self.emit(ver, .{ .math = .{ .op = cir.MathKind_add, .l = bp, .r = o, .d = s } });
        return regVal(ver, try self.castReg(ver, s, pt), ft, true);
    }

    // ------------------------------------------------------------ scopes

    pub fn newScope(self: *State, parent: ?*Scope, kind: Scope.Kind, dir: []const u8) Error!*Scope {
        const s = try self.a.create(Scope);
        s.* = .{ .parent = parent, .kind = kind, .dir = dir };
        return s;
    }
    pub fn child(self: *State, s: *Scope, kind: Scope.Kind) Error!*Scope {
        return self.newScope(s, kind, s.dir);
    }
    /// what name is bound to from s. a name hidden by @unbind is hidden from
    /// functions made after the @unbind, not from the ones made before it
    pub fn find(s: *Scope, name: []const u8) ??Val {
        var seen: ?u64 = null;
        var it: ?*Scope = s;
        while (it) |sc| : (it = sc.parent) {
            if (sc.names.get(name)) |v| {
                if (v != null) return v;
                if (seen) |t| if (sc.hidden.get(name)) |h| if (h.seq > t) return h.val;
                return @as(?Val, null);
            }
            if (seen == null) seen = sc.seen;
        }
        return null;
    }
    /// whether name, bound to runtime v, is from outside the struct block s
    /// is in: registers its body had before the block began
    fn outsideBlock(s: *Scope, name: []const u8, v: Val) bool {
        var it: ?*Scope = s;
        while (it) |sc| : (it = sc.parent) {
            if (sc.names.get(name) != null) return false;
            if (sc.kind == .structure) if (sc.own) |own|
                return own.body == v.loc.reg.ver.body() and v.loc.reg.r < own.regs;
        }
        return false;
    }
    pub fn lookup(self: *State, s: *Scope, name: []const u8, at: ?SrcRef) Error!Val {
        if (name.len > 1 and name[0] == '@') return self.builtinVal(builtinNamed(name[1..]) orelse
            return self.fail(at, "{s} isn't a builtin", .{name}));
        const v = find(s, name) orelse return self.fail(at, "`{s}` isn't bound", .{name});
        return v orelse self.fail(at, "`{s}` isn't bound", .{name});
    }
    pub fn bind(self: *State, s: *Scope, name: []const u8, v: Val, at: ?SrcRef) Error!void {
        if (s.names.get(name)) |old| if (old != null)
            return self.fail(at, "`{s}` is already bound in this scope", .{name});
        try s.names.put(self.a, name, v);
        if (v.loc == .mem and !self.isPtr(v.T) and v.T.raw == .Fn)
            if (!self.fn_names.contains(rd(u32, v).*)) try self.fn_names.put(self.a, rd(u32, v).*, name);
    }
    pub fn builtinNamed(name: []const u8) ?B {
        inline for (@typeInfo(B).@"enum".field_names) |n| if (std.mem.eql(u8, n, name)) return @field(B, n);
        return null;
    }

    // ------------------------------------------------------------ frames

    pub fn fr(self: *State, i: usize) *Frame {
        return &self.frames.items[i];
    }
    pub fn push(self: *State, f: Frame) Error!void {
        var x = f;
        x.base = @intCast(self.vals.items.len);
        try self.frames.append(self.a, x);
    }
    pub fn pushEval(self: *State, node: Ast, scope: *Scope, cx: ?*Version) Error!void {
        try self.push(.{ .tag = .eval, .node = node, .scope = scope, .cx = cx, .base = 0 });
    }
    pub fn finish(self: *State, i: usize, v0: Val) Error!void {
        std.debug.assert(i == self.frames.items.len - 1);
        if (self.seen != null) try self.note(self.fr(i).node, v0);
        var v = v0;
        // in a function's code a runtime-typed value is runtime: one
        // register, made where it's worked out, not compile-time bytes copied
        // out again at each use. the top level's names and a struct's aren't
        // a function's: every function can use them
        const f = self.fr(i);
        if (f.cx) |ver| if (ver.body() != self.init and v.loc == .mem and inFunction(f.scope) and
            !v.T.decorators.@"&" and !try self.reachesCt(v.T, 0) and try self.size(v.T) != 0)
        {
            v = regVal(ver, try self.materialize(ver, v, srcOf(f.node)), v.T, false);
        };
        if (f.unbind) |u| {
            // as @unbind: functions made during the call still see it
            self.seq += 1;
            try u.scope.hidden.put(self.a, u.name, .{ .seq = self.seq, .val = u.scope.names.get(u.name).?.? });
            try u.scope.names.put(self.a, u.name, null);
        }
        self.vals.items.len = f.base;
        self.frames.items.len = i;
        try self.vals.append(self.a, v);
    }
    /// node gave v: kept as it is now, by the text node is in seen's file
    fn note(self: *State, node: Ast, v: Val) Error!void {
        const sn = self.seen.?;
        var lo: u32 = std.math.maxInt(u32);
        var hi: u32 = 0;
        sn.extent(node, &lo, &hi);
        if (lo >= hi) return;
        // a call of nothing ends at its name: its () has no leaves
        if (node == .call) {
            const text = sn.file.?.bytes();
            var k = hi;
            if (node.call.len == 1) while (k < text.len and (text[k] == ' ' or text[k] == '\t')) {
                k += 1;
            };
            if (k + 1 < text.len and ((text[k] == '(' and text[k + 1] == ')') or (text[k] == '[' and text[k + 1] == ']'))) hi = @intCast(k + 2);
        }
        const leaf = node != .call;
        const gop = try sn.recs.getOrPut(self.a, (@as(u64, lo) << 32) | hi);
        if (!gop.found_existing) {
            gop.value_ptr.n = 0;
            gop.value_ptr.leaf = leaf;
        } else if (gop.value_ptr.leaf and !leaf) return;
        gop.value_ptr.leaf = leaf;
        gop.value_ptr.n += 1;
        gop.value_ptr.T = v.T;
        gop.value_ptr.bytes = null;
        if (v.loc == .mem) if (self.size(deref(v.T))) |n| {
            // as aligned as compile-time memory is: what's in it is read in place
            const m = try self.a.alignedAlloc(u8, .fromByteUnits(16), n);
            @memcpy(m, v.loc.mem[0..n]);
            gop.value_ptr.bytes = m;
        } else |_| {};
    }
    pub fn pop(self: *State) Val {
        return self.vals.pop().?;
    }
    pub fn become(self: *State, i: usize, tag: Tag, p: P) void {
        const f = self.fr(i);
        f.tag = tag;
        f.p = p;
        f.step = 0;
    }
    pub fn new(self: *State, comptime X: type, x: X) Error!*X {
        const p = try self.a.create(X);
        p.* = x;
        return p;
    }

    /// Runs frames until the stack is back to depth.
    pub fn run(self: *State, depth: usize) Error!void {
        while (self.frames.items.len > depth) {
            if (self.unwind) |serial| {
                try self.unwindStep(depth, serial);
                continue;
            }
            self.step() catch |e| switch (e) {
                error.CompileError => try self.recover(depth),
                else => return e,
            };
        }
    }
    pub fn recover(self: *State, depth: usize) Error!void {
        var i = self.frames.items.len;
        while (i > depth) {
            i -= 1;
            const f = self.fr(i);
            if (f.tag == .call and f.p.call.mode == .ver and f.p.call.vscope != null and !f.p.call.ver.?.done)
                _ = f.p.call.func.versions.remove(f.p.call.key);
            if (f.tag == .strct) _ = self.building.remove(f.p.strct.idx);
            if (f.tag == .compiles and !f.p.comp.typeof) {
                const st = f.p.comp;
                if (f.cx) |ver| {
                    ver.body().ir.items.len = st.ir_len;
                    ver.body().regs.items.len = st.regs_len;
                    ver.body().loops = st.loops;
                }
                self.frames.items.len = i + 1;
                self.unwind = null;
                return self.finish(i, try self.ctBoolVal(false));
            }
        }
        self.frames.items.len = depth;
        return error.CompileError;
    }
    pub fn unwindStep(self: *State, depth: usize, serial: u32) Error!void {
        const i = self.frames.items.len - 1;
        if (i < depth) return self.fail(null, "@repeat isn't inside the loop it names", .{});
        const f = self.fr(i);
        switch (f.tag) {
            .loop => if (f.p.loop.serial == serial) {
                self.unwind = null;
                self.vals.items.len = f.base;
                f.step = 0;
                return;
            },
            .block => {
                const st = f.p.blk;
                if (!st.in_defers and st.defers.items.len != 0) {
                    st.in_defers = true;
                    st.unwinding = true;
                    st.di = st.defers.items.len;
                    if (st.yielded == null) st.yielded = try self.voidVal();
                    self.vals.items.len = f.base;
                    // the defers run with the unwind paused
                    self.unwind = null;
                    f.step = 2;
                    st.serial = serial;
                    return;
                }
            },
            .call => if (f.p.call.mode != .inl and f.p.call.mode != .macro) {
                return self.fail(null, "@repeat isn't inside the loop it names", .{});
            },
            else => {},
        }
        self.vals.items.len = f.base;
        self.frames.items.len = i;
    }

    pub fn step(self: *State) Error!void {
        if (self.prof) |p| return self.stepProf(p);
        return self.stepDispatch();
    }
    fn stepProf(self: *State, p: *Prof) Error!void {
        const i = self.frames.items.len - 1;
        const f = self.fr(i);
        const tag = f.tag;
        var b: ?B = null;
        if (tag == .bargs) b = f.p.bargs.b;
        if (tag == .eval and f.step == 0 and f.node == .call and f.node.call[0] == .id) {
            const name = f.node.call[0].id.gets();
            if (name.len > 1 and name[0] == '@') b = builtinNamed(name[1..]);
        }
        var func: ?*Function = null;
        var k = i + 1;
        while (k > 0) {
            k -= 1;
            if (self.frames.items[k].tag == .call) {
                func = self.frames.items[k].p.call.func;
                break;
            }
        }
        const t0 = std.Io.Timestamp.now(self.io, .awake);
        const r = self.stepDispatch();
        const dt: u64 = @intCast(@max(0, t0.durationTo(std.Io.Timestamp.now(self.io, .awake)).nanoseconds));
        p.steps += 1;
        p.total_ns += dt;
        p.tag_ns[@intFromEnum(tag)] += dt;
        p.tag_n[@intFromEnum(tag)] += 1;
        if (b) |x| {
            p.b_ns[@intFromEnum(x)] += dt;
            p.b_n[@intFromEnum(x)] += 1;
        }
        if (func) |fu| {
            const gop = try p.fn_ns.getOrPut(self.a, fu);
            if (!gop.found_existing) gop.value_ptr.* = .{};
            gop.value_ptr.ns += dt;
            gop.value_ptr.n += 1;
        } else p.top_ns += dt;
        return r;
    }
    fn stepDispatch(self: *State) Error!void {
        const i = self.frames.items.len - 1;
        switch (self.fr(i).tag) {
            .eval => try self.stEval(i),
            .bargs => try self.stBargs(i),
            .call => try call.stCall(self, i),
            .block => try self.stBlock(i),
            .ifs => try self.stIf(i),
            .loop => try self.stLoop(i),
            .quote => try quote.stQuote(self, i),
            .strct => try self.stStruct(i),
            .file => try self.stFile(i),
            .compiles => try self.stCompiles(i),
            .apply => try self.stApply(i),
            .method => try self.stMethod(i),
            .ccall => try self.stCcall(i),
            .root_done => unreachable,
        }
    }

    // ------------------------------------------------------------ eval

    pub fn isId(x: Ast, s: []const u8) bool {
        return x == .id and std.mem.eql(u8, x.id.gets(), s);
    }

    pub fn stEval(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        const at = srcOf(f.node);
        switch (f.step) {
            0 => switch (f.node) {
                .nil => return self.finish(i, try self.voidVal()),
                .num => |r| return self.finish(i, try self.intFromText(r.gets(), at)),
                .str => |r| return self.finish(i, try self.strVal(try unescape(self.a, r.gets()))),
                .id => |r| {
                    const v = try self.lookup(f.scope, r.gets(), at);
                    // a struct's block is a namespace as a function's body
                    // is: a runtime value from outside it isn't in it
                    if (v.loc == .reg and outsideBlock(f.scope, r.gets(), v) and !call.underTypeof(self, i))
                        return self.fail(at, "can't use a runtime value from outside it: `{s}` is outside this struct's block", .{r.gets()});
                    return self.finish(i, v);
                },
                .call => |items| {
                    const head = items[0];
                    if (head == .id) {
                        const name = head.id.gets();
                        if (std.mem.eql(u8, name, "'")) {
                            if (items.len != 2) return self.failN(f.node, "' takes one argument", .{});
                            const st = try self.new(QuoteSt, .{ .root = items[1] });
                            quote.collect(self.a, &st.root, &st.jobs) catch return error.OutOfMemory;
                            self.become(i, .quote, .{ .quote = st });
                            return;
                        }
                        if (std.mem.eql(u8, name, "`")) {
                            if (items.len != 2) return self.failN(f.node, "` takes one argument", .{});
                            f.step = 2;
                            return self.pushEval(items[1], f.scope, f.cx);
                        }
                        if (std.mem.eql(u8, name, "\\") or std.mem.eql(u8, name, ".."))
                            return self.failN(f.node, "{s} only means something inside a quote", .{name});
                        if (name.len > 1 and name[0] == '@') {
                            const b = builtinNamed(name[1..]) orelse return self.failN(head, "{s} isn't a builtin", .{name});
                            return self.startBuiltin(i, b, items[1..]);
                        }
                    }
                    if (head == .call and head.call.len == 3 and head.call[0] == .id) {
                        const hv = find(f.scope, head.call[0].id.gets());
                        if (hv != null and hv.? != null and deref(hv.?.?.T).raw == .builtin and rd(B, hv.?.?).* == .@":") {
                            const m = head.call[2];
                            var name: []const u8 = undefined;
                            var args = items[1..];
                            if (m == .id) {
                                name = m.id.gets();
                            } else if (m == .call and m.call.len >= 1 and isId(m.call[0], "[]") and items.len == 1) {
                                name = "[]";
                                args = m.call[1..];
                            } else return self.failN(m, "expected a member name after :", .{});
                            const st = try self.new(MethodSt, .{ .name = name, .args = args });
                            const x = head.call[1];
                            self.become(i, .method, .{ .method = st });
                            self.fr(i).step = 1;
                            return self.pushEval(x, self.fr(i).scope, self.fr(i).cx);
                        }
                    }
                    f.step = 1;
                    return self.pushEval(head, f.scope, f.cx);
                },
            },
            1 => {
                const callee = self.pop();
                const items = f.node.call;
                // x.name or x = y with . or = overloaded: x is worked out
                // first, once, and the overload gets a fresh name bound to it
                // (a reference stays one), as x:f(args)'s method does, so
                // splicing it twice doesn't do x twice. name and y are as written
                if (items.len == 3 and (isId(items[0], ".") or isId(items[0], "=")) and deref(callee.T).raw == .Fn and !self.isPtr(callee.T)) {
                    try self.vals.append(self.a, callee);
                    f.step = 3;
                    return self.pushEval(items[1], f.scope, f.cx);
                }
                const args = try self.a.alloc(Arg, items.len - 1);
                for (items[1..], 0..) |x, k| args[k] = .{ .ast = x };
                return self.callValue(i, callee, args);
            },
            2 => {
                const v = self.pop();
                const x = try self.astOf(v, at);
                f.step = 0;
                f.node = x;
            },
            3 => {
                const recv = self.pop();
                const callee = self.pop();
                const args = try self.a.alloc(Arg, 2);
                args[0] = try self.recvArg(i, recv);
                args[1] = .{ .ast = f.node.call[2] };
                return self.callValue(i, callee, args);
            },
            else => unreachable,
        }
    }

    pub fn intFromText(self: *State, text: []const u8, at: ?SrcRef) Error!Val {
        var neg = false;
        var t = text;
        if (t.len > 0 and t[0] == '-') {
            neg = true;
            t = t[1..];
        }
        const base: u8, const digits = if (std.mem.startsWith(u8, t, "0x"))
            .{ 16, t[2..] }
        else if (std.mem.startsWith(u8, t, "0b"))
            .{ 2, t[2..] }
        else
            .{ 10, t };
        var n = try BigM.init(self.a);
        n.setString(base, digits) catch return self.fail(at, "`{s}` isn't a number", .{text});
        if (neg) n.negate();
        return self.intVal(n.toConst());
    }
    pub fn unescape(a: Allocator, raw: []const u8) Error![]const u8 {
        var bytes: List(u8) = .empty;
        var i: usize = 0;
        while (i < raw.len) {
            if (raw[i] != '\\' or i + 1 >= raw.len) {
                try bytes.append(a, raw[i]);
                i += 1;
                continue;
            }
            switch (raw[i + 1]) {
                '"', '\\' => |ch| try bytes.append(a, ch),
                'n' => try bytes.append(a, '\n'),
                'r' => try bytes.append(a, '\r'),
                't' => try bytes.append(a, '\t'),
                '0' => try bytes.append(a, 0),
                'x' => {
                    const close = std.mem.indexOfScalarPos(u8, raw, i, '}') orelse raw.len;
                    var groups = std.mem.tokenizeAny(u8, raw[i + 3 .. close], " \t");
                    while (groups.next()) |g| try bytes.append(a, std.fmt.parseInt(u8, g, 16) catch 0);
                    i = close + 1;
                    continue;
                },
                else => try bytes.append(a, raw[i + 1]),
            }
            i += 2;
        }
        return bytes.items;
    }

    /// calls what v is: a builtin, a function, a type (constructing one), a
    /// callable (a struct with a `()` member) or a C name
    pub fn callValue(self: *State, i: usize, callee: Val, args: []const Arg) Error!void {
        const f = self.fr(i);
        const at = srcOf(f.node);
        const t = deref(callee.T);
        if (!self.isPtr(t)) switch (t.raw) {
            .builtin => {
                return self.startBuiltin(i, rd(B, callee).*, try self.argAsts(args, at));
            },
            .Fn => {
                return call.startCall(self, i, self.functions.items[rd(u32, callee).*], args, false);
            },
            .type => {
                const T = try self.typeOf(callee, at);
                if (T.decorators.@"&") return self.fail(at, "a reference can't be constructed", .{});
                if (args.len != 0) return self.fail(at, "constructing a {f} takes no arguments", .{fmt.fmtT(self, T)});
                if (!self.isPtr(T)) if (self.rt_structs.get(T.raw)) |src| if (!self.building.contains(T.raw)) {
                    // its runtime fields are made here: its block runs again
                    const sc = try self.child(src.scope, .structure);
                    sc.this = T.raw;
                    sc.own = self.ownFrom(f.cx);
                    f.scope = sc;
                    self.become(i, .strct, .{ .strct = try self.new(StructSt, .{ .idx = T.raw, .items = src.items, .construct = true }) });
                    return;
                };
                return self.finish(i, try ops.construct(self, T, at));
            },
            else => if (self.entry(t) != null and self.entry(t).? == .fnptr) {
                const asts = try self.argAsts(args, at);
                self.become(i, .ccall, .{ .ccall = try self.new(CcallSt, .{ .args = asts, .fp = callee }) });
                return;
            } else if (self.isStructT(t)) {
                if (try self.member(t, "()")) |m| {
                    const fv = Val{ .T = m.m.type, .loc = .{ .mem = @constCast(m.m.value) } };
                    if (deref(fv.T).raw != .Fn) return self.fail(at, "`()` isn't a function", .{});
                    const all = try self.a.alloc(Arg, args.len + 1);
                    all[0] = try self.recvArg(i, callee);
                    @memcpy(all[1..], args);
                    return call.startCall(self, i, self.functions.items[rd(u32, fv).*], all, false);
                }
            },
        };
        return self.fail(at, "a {f} can't be called", .{fmt.fmtT(self, t)});
    }
    pub fn argAsts(self: *State, args: []const Arg, at: ?SrcRef) Error![]const Ast {
        const r = try self.a.alloc(Ast, args.len);
        for (args, 0..) |x, k| r[k] = switch (x) {
            .ast => |y| y,
            .val => return self.fail(at, "a builtin can't take a value here", .{}),
        };
        return r;
    }

    // ------------------------------------------------------------ builtins

    pub fn startBuiltin(self: *State, i: usize, b: B, args: []const Ast) Error!void {
        const f = self.fr(i);
        const at = srcOf(f.node);
        switch (b) {
            .@"fn" => {
                if (args.len != 3) return self.fail(at, "@fn takes [params], a return type and a body", .{});
                const ps = args[0];
                if (ps != .call or !isId(ps.call[0], "[]")) return self.fail(at, "@fn's parameters are a [] list", .{});
                for (ps.call[1..]) |p| if (p != .call or p.call.len != 3 or !isId(p.call[0], "as") or p.call[1] != .id)
                    return self.failN(p, "a parameter is `name as T`", .{});
                const func = try self.new(Function, .{
                    .id = @intCast(self.functions.items.len),
                    .params = ps.call[1..],
                    .ret = args[1],
                    .body = args[2],
                    .scope = f.scope,
                    .loc = at,
                    .def_at = self.written(f.cx),
                    .seq = self.seq + 1,
                });
                self.seq += 1;
                try self.functions.append(self.a, func);
                return self.finish(i, try self.fnVal(func.id));
            },
            .@"{}" => return self.startBlock(i, args, true),
            .@"struct" => {
                if (args.len != 1) return self.fail(at, "@struct takes a block", .{});
                const blk = args[0];
                const items: []const Ast = if (blk == .call and isId(blk.call[0], "{}")) blk.call[1..] else &.{blk};
                const idx = try self.types.add(self.a, &self.decors, .{ .@"struct" = &.{} });
                const sc = try self.child(f.scope, .structure);
                sc.this = idx;
                sc.own = self.ownFrom(f.cx);
                try self.building.put(self.a, idx, sc);
                if (at) |x| try self.struct_at.put(self.a, idx, x);
                const parent = f.scope;
                f.scope = sc;
                self.become(i, .strct, .{ .strct = try self.new(StructSt, .{ .idx = idx, .items = items }) });
                try self.rt_structs.put(self.a, idx, .{ .items = items, .scope = parent, .runtime = f.cx != null });
            },
            .@"if" => {
                if (args.len < 2 or args.len > 3) return self.fail(at, "@if takes a condition and one or two branches", .{});
                self.become(i, .ifs, .{ .ifs = try self.new(IfSt, .{ .args = args }) });
            },
            .loop => {
                if (args.len != 1) return self.fail(at, "@loop takes a body", .{});
                // outside a function there's nothing for it to be: not
                // runtime code, and compile time repeats with functions
                var sc: ?*Scope = f.scope;
                while (sc) |x| : (sc = x.parent) {
                    if (x.kind == .func) break;
                } else return self.fail(at, "a loop has to be in a function", .{});
                self.serial += 1;
                self.become(i, .loop, .{ .loop = try self.new(LoopSt, .{ .serial = self.serial }) });
            },
            .thisloop => {
                if (f.cx) |ver| {
                    if (ver.body().loops == 0) return self.fail(at, "@thisloop() isn't in a loop", .{});
                    return self.finish(i, try self.intOf(ver.body().loops));
                }
                var k = i;
                while (k > 0) {
                    k -= 1;
                    const g = self.fr(k);
                    if (g.tag == .loop and g.cx == null) return self.finish(i, try self.intOf(g.p.loop.serial));
                    if (g.tag == .call and (g.p.call.mode == .ct or g.p.call.mode == .interp) and g.step >= 4) break;
                }
                return self.fail(at, "@thisloop() isn't in a loop", .{});
            },
            .@"defer" => {
                if (args.len != 1) return self.fail(at, "@defer takes what to run", .{});
                const blk = self.blockOf(i) orelse return self.fail(at, "@defer isn't in a block", .{});
                try blk.defers.append(self.a, args[0]);
                return self.finish(i, try self.voidVal());
            },
            .yield => {
                var k = i;
                while (k > 0) {
                    k -= 1;
                    const g = self.fr(k);
                    if (g.tag == .block and g.p.blk.in_defers) return self.finish(i, g.p.blk.yielded.?);
                }
                return self.fail(at, "@yield() is only in deferred code", .{});
            },
            .whendone => {
                if (args.len != 1) return self.fail(at, "@whendone takes a block", .{});
                if (f.cx != null and f.cx.?.body() != self.init) return self.fail(at, "@whendone is for the top level and compile-time code", .{});
                try self.whendone.append(self.a, .{ .node = args[0], .scope = f.scope });
                return self.finish(i, try self.voidVal());
            },
            .compiles, .typeof => {
                if (args.len != 1) return self.fail(at, "@{s} takes one expression", .{@tagName(b)});
                const st = try self.new(CompSt, .{
                    .ir_len = if (f.cx) |v| v.body().ir.items.len else 0,
                    .regs_len = if (f.cx) |v| v.body().regs.items.len else 0,
                    .loops = if (f.cx) |v| v.body().loops else 0,
                    .arg = args[0],
                    .typeof = b == .typeof,
                });
                self.become(i, .compiles, .{ .comp = st });
            },
            .outlineast => {
                if (args.len != 1 or args[0] != .call) return self.fail(at, "@outlineast takes a macro call", .{});
                const st = try self.new(MethodSt, .{ .name = "", .args = args[0].call[1..] });
                self.become(i, .method, .{ .method = st });
                self.fr(i).step = 10;
                return self.pushEval(args[0].call[0], self.fr(i).scope, self.fr(i).cx);
            },
            .fnptr => {
                if (args.len != 2 or args[0] != .call or !isId(args[0].call[0], "[]"))
                    return self.fail(at, "@fnptr takes [argument types] and a result type", .{});
                const flat = try self.a.alloc(Ast, args[0].call.len);
                @memcpy(flat[0 .. flat.len - 1], args[0].call[1..]);
                flat[flat.len - 1] = args[1];
                self.become(i, .bargs, .{ .bargs = try self.new(BargsSt, .{ .b = b, .args = flat }) });
            },
            .@"extern" => {
                if (args.len != 4 or args[2] != .call or !isId(args[2].call[0], "[]"))
                    return self.fail(at, "@extern takes a name, a function, [argument types] and a result type", .{});
                const items = args[2].call[1..];
                const flat = try self.a.alloc(Ast, items.len + 3);
                flat[0] = args[0];
                flat[1] = args[1];
                @memcpy(flat[2 .. flat.len - 1], items);
                flat[flat.len - 1] = args[3];
                self.become(i, .bargs, .{ .bargs = try self.new(BargsSt, .{ .b = b, .args = flat }) });
            },
            else => {
                const syntax: u32 = switch (b) {
                    .gensym, .unbind, .bind => 1,
                    .@".", .@":", .offsetof => 2,
                    else => 0,
                };
                self.become(i, .bargs, .{ .bargs = try self.new(BargsSt, .{ .b = b, .args = args, .syntax = syntax }) });
            },
        }
    }
    pub fn blockOf(self: *State, i: usize) ?*BlockSt {
        var k = i;
        while (k > 0) {
            k -= 1;
            const g = self.fr(k);
            if (g.tag == .block and !g.p.blk.in_defers) return g.p.blk;
            if (g.tag == .call and g.step >= 4) return null;
        }
        return null;
    }

    pub fn stBargs(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        const st = f.p.bargs;
        if (st.k < st.args.len) {
            const k = st.k;
            st.k += 1;
            if (st.syntax & (@as(u32, 1) << @intCast(k)) != 0) {
                try self.vals.append(self.a, try self.astVal(st.args[k]));
                return;
            }
            return self.pushEval(st.args[k], f.scope, f.cx);
        }
        const vs = try self.a.dupe(Val, self.vals.items[f.base..]);
        return builtins.apply(self, i, st.b, vs);
    }



    pub fn parseFile(self: *State, path: []const u8, at: ?SrcRef) Error![]const Ast {
        const file = try self.a.create(FileItem);
        const name = try self.a.dupeSentinel(u8, path, 0);
        file.* = if (self.sources.get(path)) |text|
            .{ .disk = .{ .filename = name, .content = text } }
        else
            FileItem.fromfileAlloc(self.a, self.io, name) catch
                return self.fail(at, "can't read {s}", .{path});
        var d: parse.Diagnostic = .{};
        const tree = parse.parse(self.a, file, &d) catch |e| switch (e) {
            error.OutOfMemory => return error.OutOfMemory,
            else => return self.fail(.{ .src = file, .off = d.off, .len = d.len }, "syntax error: {s}", .{d.msg}),
        };
        return tree.call[1..];
    }

    /// an ast atom with this text
    pub fn synth(self: *State, comptime tag: std.meta.Tag(Ast), text: []const u8) Error!Ast {
        const fi = try self.a.create(FileItem);
        var l: List(u8) = .empty;
        try l.appendSlice(self.a, text);
        fi.* = .{ .memory = l };
        return @unionInit(Ast, @tagName(tag), SrcRef{ .src = fi, .off = 0, .len = @intCast(text.len) });
    }
    pub fn astText(self: *State, x: Ast) Error![]const u8 {
        return switch (x) {
            .id, .num => |r| r.gets(),
            .str => |r| try unescape(self.a, r.gets()),
            .nil => "",
            .call => blk: {
                var w: std.Io.Writer.Allocating = .init(self.a);
                x.format(&w.writer) catch return error.OutOfMemory;
                break :blk w.written();
            },
        };
    }

    // C names: a builtin `c` value carries the name after its tag

    // ------------------------------------------------------------ places


    // ------------------------------------------------------------ values







    // ------------------------------------------------------------ blocks

    pub fn startBlock(self: *State, i: usize, items: []const Ast, scoped: bool) Error!void {
        const f = self.fr(i);
        if (scoped) f.scope = try self.child(f.scope, .block);
        self.become(i, .block, .{ .blk = try self.new(BlockSt, .{ .items = items }) });
    }
    pub fn stBlock(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        const st = f.p.blk;
        switch (f.step) {
            0 => {
                if (st.i < st.items.len) {
                    self.vals.items.len = f.base;
                    const k = st.i;
                    st.i += 1;
                    return self.pushEval(st.items[k], f.scope, f.cx);
                }
                const v = if (self.vals.items.len > f.base) self.pop() else try self.voidVal();
                if (st.defers.items.len == 0) return self.finish(i, v);
                st.yielded = v;
                st.in_defers = true;
                st.di = st.defers.items.len;
                self.vals.items.len = f.base;
                f.step = 2;
            },
            2 => {
                self.vals.items.len = f.base;
                if (st.di > 0) {
                    st.di -= 1;
                    return self.pushEval(st.defers.items[st.di], f.scope, f.cx);
                }
                if (st.unwinding) {
                    st.defers.items.len = 0;
                    self.unwind = st.serial;
                    return;
                }
                if (st.repeat) |d| try self.emit(f.cx.?, .{ .repeat = @intCast(d) });
                return self.finish(i, st.yielded.?);
            },
            else => unreachable,
        }
    }

    // ------------------------------------------------------------ if, loop

    pub fn stIf(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        const st = f.p.ifs;
        const at = srcOf(f.node);
        switch (f.step) {
            0 => {
                f.step = 1;
                return self.pushEval(st.args[0], f.scope, f.cx);
            },
            1 => {
                const c = self.pop();
                // decided while compiling when it's compile-time code or a
                // compile-time condition; a runtime bool is a runtime if,
                // both branches code, whatever it happens to be
                if (f.cx == null or self.isCt(c.T)) {
                    const k = try self.boolOf(f.cx, c, at);
                    if (!k and st.args.len == 2) return self.finish(i, try self.voidVal());
                    const branch = st.args[if (k) 1 else 2];
                    f.tag = .eval;
                    f.node = branch;
                    f.step = 0;
                    f.p = .none;
                    return;
                }
                const ver = f.cx orelse return self.fail(at, "a runtime value can't be used while compiling", .{});
                const r = try self.materialize(f.cx, c, at);
                try self.emit(ver, .{ .@"if" = r });
                f.step = 2;
                return self.pushEval(st.args[1], f.scope, f.cx);
            },
            2 => {
                const ver = f.cx.?;
                const v = self.pop();
                if (deref(v.T).raw == .void and !self.isPtr(v.T)) st.then_void = true else {
                    const t = try self.unq(v.T);
                    try self.checkRuntime(t, at);
                    const d = try self.newReg(ver, t);
                    st.res = regVal(ver, d, t, false);
                    _ = try self.assignReg(ver, d, try ops.convert(self, f.cx, v, t, at), at);
                }
                try self.emit(ver, .@"else");
                f.step = 3;
                if (st.args.len == 2) return self.vals.append(self.a, try self.voidVal());
                return self.pushEval(st.args[2], f.scope, f.cx);
            },
            3 => {
                const ver = f.cx.?;
                const v = self.pop();
                if (st.res) |res| {
                    if (deref(v.T).raw == .void and !self.isPtr(v.T)) {
                        st.res = null;
                    } else {
                        _ = try self.assignReg(ver, res.loc.reg.r, try ops.convert(self, f.cx, v, res.T, at), at);
                    }
                }
                try self.emit(ver, .endif);
                return self.finish(i, st.res orelse try self.voidVal());
            },
            else => unreachable,
        }
    }
    pub fn assignReg(self: *State, ver: *Version, d: Reg, v: Val, at: ?SrcRef) Error!void {
        const l = try self.materialize(ver, v, at);
        try self.emit(ver, .{ .mov = .{ .kind = cir.MOV_VV, .l = l, .r = d, .size = try self.size(deref(v.T)) } });
    }

    pub fn stLoop(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        const st = f.p.loop;
        const at = srcOf(f.node);
        const body = f.node.call[1];
        switch (f.step) {
            0 => {
                if (f.cx) |ver| {
                    try self.emit(ver, .loop);
                    ver.body().loops += 1;
                }
                f.step = 1;
                return self.pushEval(body, f.scope, f.cx);
            },
            1 => {
                const v = self.pop();
                const ver = f.cx orelse return self.finish(i, v);
                var res: ?Val = null;
                if (!(deref(v.T).raw == .void and !self.isPtr(v.T))) {
                    const t = try self.unq(v.T);
                    try self.checkRuntime(t, at);
                    const d = try self.newReg(ver, t);
                    try self.assignReg(ver, d, v, at);
                    res = regVal(ver, d, t, false);
                }
                try self.emit(ver, .endloop);
                ver.body().loops -= 1;
                _ = st;
                return self.finish(i, res orelse try self.voidVal());
            },
            else => unreachable,
        }
    }

    // ------------------------------------------------------------ quote


    // ------------------------------------------------------------ struct, file

    pub fn stStruct(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        const st = f.p.strct;
        const at = srcOf(f.node);
        if (st.i < st.items.len) {
            self.vals.items.len = f.base;
            const k = st.i;
            st.i += 1;
            return self.pushEval(st.items[k], f.scope, f.cx);
        }
        if (st.construct) {
            const v = try self.constructed(f.cx, st.idx, f.scope, at);
            return self.finish(i, v);
        }
        const rt = try self.setMembers(st.idx, f.scope, at);
        _ = self.building.remove(st.idx);
        if (!rt) _ = self.rt_structs.remove(st.idx);
        return self.finish(i, try self.typeVal(self.mk(st.idx)));
    }
    /// A location in construction storage. Names and view types do not
    /// participate in identity: a cast or a subobject keeps the same root.
    const StoragePlace = struct {
        memory: ?usize = null,
        version: ?*Version = null,
        register: Reg = 0,
        indirect: bool = false,
        offset: usize = 0,
        /// an offset only known at runtime: no place in a layout
        runtime_offset: bool = false,

        fn same(a: StoragePlace, b: StoragePlace) bool {
            return a.memory == b.memory and a.version == b.version and
                a.register == b.register and a.indirect == b.indirect;
        }
    };

    // Follow only single-definition registers. A computed address whose
    // offset is not known has no fixed position in an instance layout.
    fn regDefinition(ver: *Version, r: Reg) ?IrNode {
        var result: ?IrNode = null;
        for (ver.body().ir.items) |inst| {
            const dest: ?Reg = switch (inst.node) {
                .mov => |m| if (m.kind == cir.MOV_VV or m.kind == cir.MOV_PV) m.r else null,
                .rom => |n| n.d,
                .math => |n| n.d,
                .cast => |n| n.d,
                .ldp => |n| n.d,
                .arg => |n| n.d,
                .call => |n| n.d,
                .@"fn" => |n| n.d,
                .c => |n| n.d,
                else => null,
            };
            if (dest != null and dest.? == r) {
                if (result != null) return null;
                result = inst.node;
            }
        }
        return result;
    }

    fn regInteger(self: *State, ver: *Version, r: Reg, depth: usize) ?i128 {
        if (depth > 128) return null;
        const n = regDefinition(ver, r) orelse return null;
        return switch (n) {
            // only a compile-time constant: a runtime one is runtime,
            // whatever it happens to be
            .rom => |v| if (self.isCInt(ver.body().regs.items[r]) and self.ct_regs.contains(.{ .body = ver.body(), .r = r })) readC(ver.body().regs.items[r], self.rom.items.ptr + v.off) else null,
            .cast => |v| self.regInteger(ver, v.l, depth + 1),
            .mov => |v| if (v.kind == cir.MOV_VV) self.regInteger(ver, v.l, depth + 1) else null,
            else => null,
        };
    }

    fn regStorage(self: *State, ver: *Version, r: Reg, depth: usize, at: ?SrcRef) Error!StoragePlace {
        if (depth > 128) return self.fail(at, "a struct member's storage can't be resolved", .{});
        if (regDefinition(ver, r)) |n| switch (n) {
            .ldp => |v| return .{ .version = ver.body(), .register = v.l },
            .cast => |v| {
                // A narrowing integer conversion can destroy an address.
                const dest = ver.body().regs.items[v.d];
                const source = ver.body().regs.items[v.l];
                if ((try self.size(dest)) >= @sizeOf(usize) and (try self.size(source)) >= @sizeOf(usize))
                    return self.regStorage(ver, v.l, depth + 1, at);
            },
            .mov => |v| if (v.kind == cir.MOV_VV) return self.regStorage(ver, v.l, depth + 1, at),
            .call => |v| {
                // Ordinary conversion and reference-returning functions can
                // preserve a caller's storage even when emitted out of line.
                if (regDefinition(ver, v.@"fn")) |callee| if (callee == .@"fn") {
                    const target = self.versions.items[callee.@"fn".fnid];
                    var returned: ?StoragePlace = null;
                    for (target.body().ir.items) |inst| if (inst.node == .ret) {
                        const p = try self.regStorage(target, inst.node.ret, depth + 1, at);
                        if (returned) |old| {
                            if (!old.same(p) or old.offset != p.offset) {
                                returned = null;
                                break;
                            }
                        } else returned = p;
                    };
                    if (returned) |p| if (p.version == target.body() and p.indirect) {
                        if (regDefinition(target, p.register)) |arg| if (arg == .arg) {
                            var caller = try self.regStorage(ver, v.args[arg.arg.idx], depth + 1, at);
                            caller.offset += p.offset;
                            return caller;
                        };
                    };
                };
            },
            .math => |v| if (v.op == cir.MathKind_add or v.op == cir.MathKind_sub) {
                if (self.regInteger(ver, v.r, 0)) |amount| {
                    var place = try self.regStorage(ver, v.l, depth + 1, at);
                    const lt = ver.body().regs.items[v.l];
                    const scale = if (self.isPtr(lt)) try self.size(try self.pointee(lt)) else 1;
                    const off = @as(i128, @intCast(place.offset)) + (if (v.op == cir.MathKind_add) amount else -amount) * @as(i128, @intCast(scale));
                    place.offset = std.math.cast(usize, off) orelse return self.fail(at, "a struct member points before its storage", .{});
                    return place;
                }
                return .{ .version = ver.body(), .register = r, .runtime_offset = true };
            },
            else => {},
        };
        return .{ .version = ver.body(), .register = r, .indirect = true };
    }

    fn storagePlace(self: *State, v: Val, name: []const u8, at: ?SrcRef) Error!StoragePlace {
        const place: StoragePlace = switch (v.loc) {
            .mem => |m| blk: {
                const addr = @intFromPtr(m);
                const allocation = self.allocOf(addr) orelse return self.fail(at, "a struct member has no storage", .{});
                break :blk .{ .memory = allocation.base, .offset = addr - allocation.base };
            },
            .reg => |r| blk: {
                const p = if (r.ind) try self.regStorage(r.ver, r.r, 0, at) else StoragePlace{ .version = r.ver.body(), .register = r.r };
                if (p.runtime_offset) return self.fail(at, "`{s}` is at an offset only known at runtime, and a struct's members are where its block put them: keep the offset in a field and index with it in a function", .{name});
                if (p.indirect) return self.fail(at, "a struct member's backing storage must be known during construction", .{});
                break :blk p;
            },
        };
        const span = if (place.memory) |addr| self.allocOf(addr).?.len else try self.size(place.version.?.regs.items[place.register]);
        if (place.offset > span or (try self.size(deref(v.T))) > span - place.offset)
            return self.fail(at, "a struct member extends beyond its backing storage", .{});
        return place;
    }

    /// Allocate each backing region once; member references select views
    /// into it. This works for aliases, differently typed views and subobjects.
    fn layoutStorage(self: *State, members: []TypeMap.StructMember, places: []const ?StoragePlace) Error!void {
        var end: usize = 0;
        for (members, 0..) |_, i| {
            const p = places[i] orelse continue;
            var seen = false;
            for (places[0..i]) |earlier| if (earlier) |q| {
                if (p.same(q)) {
                    seen = true;
                    break;
                }
            };
            if (seen) continue;
            const span: usize = if (p.memory) |addr| self.allocOf(addr).?.len else try self.size(p.version.?.regs.items[p.register]);
            var alignment: usize = if (p.version) |ver| (try self.layout(ver.regs.items[p.register])).alignment else self.allocOf(p.memory.?).?.alignment;
            for (members, places) |m, loc| if (loc) |q| {
                if (!p.same(q)) continue;
                const l = try self.layout(m.type);
                if (q.offset > span or l.size > span - q.offset)
                    return self.fail(null, "struct member `{s}` extends beyond its backing storage", .{m.name});
                alignment = @max(alignment, l.alignment);
            };
            const base = std.mem.alignForward(usize, end, alignment);
            const initial = try self.mem(span);
            if (p.memory) |addr| @memcpy(initial[0..span], @as([*]const u8, @ptrFromInt(addr))[0..span]);
            members[i].storage = .{ .offset = base, .size = span, .alignment = @intCast(alignment), .type = if (p.memory) |addr| self.allocOf(addr).?.type else p.version.?.regs.items[p.register], .value = initial };
            for (members, places) |*m, loc| if (loc) |q| {
                if (p.same(q)) m.offset = base + q.offset;
            };
            end = base + span;
        }
    }

    fn ownFrom(self: *State, cx: ?*Version) @FieldType(Scope, "own") {
        const body = if (cx) |v| v.body() else null;
        return .{ .alloc = self.alloc_seq, .body = body, .regs = if (body) |b| b.regs.items.len else 0 };
    }
    /// whether p is storage the struct's block made
    fn ownStorage(self: *State, scope: *Scope, p: StoragePlace) bool {
        const own = scope.own orelse return true;
        if (p.memory) |addr| return self.allocOf(addr).?.seq >= own.alloc;
        return p.version == own.body and p.register >= own.regs;
    }

    /// the struct's members: what its block bound. a reference to storage
    /// the block made is a field, a view of it; a reference to storage from
    /// outside stays one, and belongs to the type.
    /// whether a field is made at runtime
    pub fn setMembers(self: *State, idx: TypeIdx, scope: *Scope, at: ?SrcRef) Error!bool {
        var ms: List(TypeMap.StructMember) = .empty;
        var places: List(?StoragePlace) = .empty;
        var rt = false;
        // a block run by runtime code makes its runtime-typed members at
        // runtime, whatever they happen to be
        const in_rt = if (self.rt_structs.get(idx)) |src| src.runtime else false;
        var it = scope.names.iterator();
        while (it.next()) |e| {
            const v = e.value_ptr.* orelse continue;
            const t = deref(v.T);
            const place = if (v.T.decorators.@"&") try self.storagePlace(v, e.key_ptr.*, at) else null;
            if (place) |p| if (!self.ownStorage(scope, p)) {
                if (p.memory == null) return self.fail(at, "`{s}` refers to runtime storage from outside the struct's block: let makes a field of its own", .{e.key_ptr.*});
                try places.append(self.a, null);
                try ms.append(self.a, .{ .type = v.T, .value = v.loc.mem, .name = e.key_ptr.*, .field = false });
                continue;
            };
            const field = place != null;
            try places.append(self.a, place);
            if (in_rt and !try self.reachesCt(t, 0) and try self.size(t) != 0) {
                if (!field) return self.fail(at, "`{s}` is a runtime value: only a field can be made at runtime", .{e.key_ptr.*});
                try self.checkRuntime(t, at);
                rt = true;
                try ms.append(self.a, .{ .type = t, .value = try self.mem(try self.size(t)), .name = e.key_ptr.*, .field = true });
                continue;
            }
            if (field and t.raw == .any and !self.isPtr(t)) return self.fail(at, "a field can't be @any()", .{});
            if (field and !self.isPtr(t) and self.building.contains(t.raw)) return self.fail(at, "that struct is still being defined", .{});
            // nothing in it: nowhere it has to be read from
            const n = try self.size(t);
            const bytes = try self.mem(n);
            if (n != 0) @memcpy(bytes[0..n], v.loc.mem[0..n]);
            try ms.append(self.a, .{ .type = t, .value = bytes, .name = e.key_ptr.*, .field = field });
        }
        try self.layoutStorage(ms.items, places.items);
        try self.types.set(self.a, &self.decors, idx, .{ .@"struct" = ms.items });
        return rt;
    }
    /// a value of the struct from its block, run again: its fields are what
    /// the block bound them to this time
    pub fn constructed(self: *State, cx: ?*Version, idx: TypeIdx, scope: *Scope, at: ?SrcRef) Error!Val {
        const t = self.mk(idx);
        const k = try ops.construct(self, t, at);
        const ms = self.entry(t).?.@"struct";
        // The type's layout cannot depend on which construction is running.
        const current = try self.a.dupe(TypeMap.StructMember, ms);
        const places = try self.a.alloc(?StoragePlace, ms.len);
        for (ms, 0..) |m, j| {
            current[j].storage = null;
            const b = (scope.names.get(m.name) orelse null);
            places[j] = if (m.field and b != null) try self.storagePlace(b.?, m.name, at) else null;
        }
        try self.layoutStorage(current, places);
        for (ms, current) |expected, actual| {
            if (expected.offset != actual.offset or (expected.storage == null) != (actual.storage == null))
                return self.fail(at, "construction changed the struct's storage layout", .{});
            if (expected.storage) |storage| {
                const now = actual.storage.?;
                if (storage.offset != now.offset or storage.size != now.size or storage.alignment != now.alignment)
                    return self.fail(at, "construction changed the struct's storage layout", .{});
            }
        }
        var rt = false;
        for (ms) |m| {
            const storage = m.storage orelse continue;
            const b = (scope.names.get(m.name) orelse continue) orelse continue;
            const p = try self.storagePlace(b, m.name, at);
            if (p.memory) |addr| {
                @memcpy(k.loc.mem[storage.offset..][0..storage.size], @as([*]const u8, @ptrFromInt(addr))[0..storage.size]);
            } else rt = true;
        }
        if (!rt) return k;
        const ver = cx orelse return self.fail(at, "a runtime value can't be used while compiling", .{});
        const r = try ops.copy(self, cx, regVal(ver, try self.materialize(cx, k, at), t, false), at);
        for (ms) |m| {
            const storage = m.storage orelse continue;
            const b = (scope.names.get(m.name) orelse continue) orelse continue;
            const p = try self.storagePlace(b, m.name, at);
            if (p.memory != null) continue;
            const root_type = p.version.?.regs.items[p.register];
            const dst = try self.subVal(cx, r, storage.offset, root_type, at);
            const address = try self.addrOf(cx, dst, at);
            try self.emit(ver, .{ .mov = .{ .kind = cir.MOV_VP, .l = p.register, .r = address, .size = storage.size } });
        }
        return r;
    }
    pub fn stFile(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        const st = f.p.file;
        if (st.i < st.items.len) {
            self.vals.items.len = f.base;
            const k = st.i;
            st.i += 1;
            return self.pushEval(st.items[k], f.scope, f.cx);
        }
        const v = if (self.vals.items.len > f.base) self.pop() else try self.voidVal();
        try self.files.put(self.a, st.path, .{ .done = v });
        return self.finish(i, v);
    }
    pub fn stCompiles(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        switch (f.step) {
            0 => {
                f.step = 1;
                return self.pushEval(f.p.comp.arg, try self.child(f.scope, .block), f.cx);
            },
            else => {
                const st = f.p.comp;
                const v = self.pop();
                if (f.cx) |ver| {
                    ver.body().ir.items.len = st.ir_len;
                    ver.body().regs.items.len = st.regs_len;
                }
                if (st.typeof) return self.finish(i, try self.typeVal(v.T));
                return self.finish(i, try self.ctBoolVal(true));
            },
        }
    }
    pub fn stApply(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        const st = f.p.apply;
        const at = srcOf(f.node);
        if (f.step == 1) try st.out.append(self.a, try self.astOf(self.pop(), at));
        if (st.k < st.items.len) {
            const k = st.k;
            st.k += 1;
            f.step = 1;
            const args = try self.a.alloc(Arg, 1);
            args[0] = .{ .val = try self.astVal(st.items[k]) };
            try self.push(.{ .tag = .eval, .node = f.node, .scope = f.scope, .cx = f.cx, .base = 0 });
            const j = self.frames.items.len - 1;
            return self.callValue(j, st.f, args);
        }
        return self.finish(i, try self.astVal(.{ .call = st.out.items }));
    }
    /// x:m(args), or x(args) by x's (): x, already evaluated, as a fresh name
    /// bound to it where the call is. A macro gets that name, an ast that
    /// means x there; anything else gets x itself; x is evaluated once
    pub fn recvArg(self: *State, i: usize, recv: Val) Error!Arg {
        const f = self.fr(i);
        self.serial += 1;
        const id = try self.synth(.id, try std.fmt.allocPrint(self.a, "self_{d}", .{self.serial}));
        try self.bind(f.scope, id.id.gets(), recv, srcOf(f.node));
        // only for the call: in a struct's block it would be a member
        f.unbind = .{ .scope = f.scope, .name = id.id.gets() };
        return .{ .ast = id };
    }
    pub fn stMethod(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        const st = f.p.method;
        const at = srcOf(f.node);
        // what x:f(args) is: (x.f)(x, args), done
        if (f.step == 20) return self.finish(i, self.pop());
        const recv = self.pop();
        if (f.step == 10) {
            // @outlineast: the macro's expansion, unevaluated
            if (deref(recv.T).raw != .Fn) return self.fail(at, "@outlineast takes a macro call", .{});
            const args = try self.a.alloc(Arg, st.args.len);
            for (st.args, 0..) |x, k| args[k] = .{ .ast = x };
            return call.startCall(self, i, self.functions.items[rd(u32, recv).*], args, true);
        }
        // x:f(args) is sugar for (x.f)(x, args), with x worked out once: it's
        // bound to a fresh name, and both places use that. `.` is whatever
        // it's bound to here, so overloading . overloads : too
        const x = (try self.recvArg(i, recv)).ast;
        const callee = try self.a.dupe(Ast, &.{ try self.synth(.id, "."), x, try self.synth(.id, st.name) });
        const items = try self.a.alloc(Ast, st.args.len + 2);
        items[0] = .{ .call = callee };
        items[1] = x;
        @memcpy(items[2..], st.args);
        f.step = 20;
        return self.pushEval(.{ .call = items }, f.scope, f.cx);
    }
    pub fn stCcall(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        const st = f.p.ccall;
        const at = srcOf(f.node);
        if (st.k < st.args.len) {
            const k = st.k;
            st.k += 1;
            return self.pushEval(st.args[k], f.scope, f.cx);
        }
        return self.callFnptr(i, st.fp, self.vals.items[f.base..], at);
    }

    pub fn callFnptr(self: *State, i: usize, fp: Val, vs: []const Val, at: ?SrcRef) Error!void {
        const f = self.fr(i);
        const ts = self.entry(deref(fp.T)).?.fnptr;
        const ver = f.cx orelse return self.fail(at, "a function pointer only exists at runtime", .{});
        if (vs.len != ts.len - 1) return self.fail(at, "this function pointer takes {d} arguments, not {d}", .{ ts.len - 1, vs.len });
        var args: List(Reg) = .empty;
        for (vs, ts[0 .. ts.len - 1]) |v, t| {
            const c = try ops.convert(self, f.cx, v, t, at);
            // a reference parameter takes where the value is
            if (t.decorators.@"&") {
                try args.append(self.a, try self.addrOf(f.cx, c, at));
                continue;
            }
            if (t.raw == .void and !self.isPtr(t)) continue;
            try args.append(self.a, try self.materialize(f.cx, c, at));
        }
        try args.append(self.a, cir.Reg_term);
        const R = ts[ts.len - 1];
        const ref = R.decorators.@"&";
        const d = try self.newReg(ver, if (ref) try self.ptrTo(deref(R)) else R);
        try self.emit(ver, .{ .call = .{ .@"fn" = try self.materialize(f.cx, fp, at), .d = d, .args = args.items.ptr } });
        if (ref) return self.finish(i, regVal(ver, d, R, true));
        return self.finish(i, if (R.raw == .void and !self.isPtr(R)) try self.voidVal() else regVal(ver, d, R, false));
    }

    // ------------------------------------------------------------ calls



    // ------------------------------------------------------------ the program

    /// Evaluates the root file: what it gives is the program. its top level
    /// is compile-time code, as everything outside a function is: runtime
    /// code is only ever in a function
    pub fn runRoot(self: *State, path: []const u8) Error!void {
        const items = try self.parseFile(path, null);
        const scope = try self.newScope(self.root, .file, std.fs.path.dirname(path) orelse ".");
        try self.push(.{ .tag = .file, .node = .{ .call = &.{} }, .scope = scope, .cx = null, .base = 0, .p = .{ .file = try self.new(FileSt, .{ .path = path, .items = items }) } });
        try self.files.put(self.a, path, .busy);
        try self.run(0);
        var v = self.pop();
        for (self.whendone.items) |w| {
            try self.pushEval(w.node, w.scope, null);
            try self.run(0);
            _ = self.pop();
        }
        const t = deref(v.T);
        if (t.raw == .Fn and !self.isPtr(t)) {
            v = try call.programFn(self, v);
        } else if (self.isStructT(t) and (try self.member(t, "()")) != null) {
            v = try call.programFn(self, v);
            self.init.ret = try self.unq(t);
            try self.emit(self.init, .{ .ret = try self.materialize(self.init, v, null) });
        }
        if (self.init.ir.items.len == 0 or self.init.ir.items[self.init.ir.items.len - 1].node != .ret)
            try self.emit(self.init, .{ .ret = cir.Reg_term });
        self.init.done = true;
        self.program = v;
        // a program has C's main: an @extern can be main only when the file
        // gives none, nothing
        if (self.hasProgram()) for (self.externs.items) |e| if (std.mem.eql(u8, e.name, "main"))
            return self.fail(null, "the file gives a program, which is C's main: an @extern main is for a file that gives nothing", .{});
        // every body is made: compile-time memory is as it'll stay
        try self.placeAddresses();
    }

    /// the root file gave something: a program, which C's main runs. a file
    /// that gives nothing (void) has no main of its own
    pub fn hasProgram(self: *State) bool {
        const t = deref(self.program.?.T);
        return !(t.raw == .void and !self.isPtr(t));
    }

    /// there's a C main to run: the program's, or an @extern main
    pub fn hasMain(self: *State) bool {
        if (self.hasProgram()) return true;
        for (self.externs.items) |e| if (std.mem.eql(u8, e.name, "main")) return true;
        return false;
    }

    // ------------------------------------------------------------ printing

};
