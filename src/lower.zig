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
const CtInt = types.CtInt;
const B = types.BuiltinTypes;
const ops = @import("ops.zig");
const builtins = @import("builtins.zig");
const call = @import("call.zig");
const branch = @import("branch.zig");
const quote = @import("quote.zig");
const ctor_plan = @import("constructor.zig");
const expansion = @import("expansion.zig");
const fmt = @import("fmt.zig");
const irm = @import("ir.zig");
const storage_map = @import("storage.zig");
const cinfo = @import("cinfo.zig");
const IrNode = irm.IrNode;
const Reg = IrNode.Reg;
const cir = irm.c;
const BigConst = std.math.big.int.Const;
const BigM = std.math.big.int.Managed;

pub const Error = error{ CompileError, OutOfMemory };

pub const Diag = struct {
    msg: []const u8 = "",
    at: SrcRef.Optional = .{},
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
    // Constructors have one fixed signature, resolved at declaration.
    constructor: ?struct { params: []Type, version: *Version } = null,
    coroutine: bool = false,
    id: u32,
    params: []const Ast,
    ret: ?Ast, // a constructor returns its own type implicitly
    body: Ast,
    // Private to this closure, even when several functions share the source AST.
    resolved: ?*Ast = null,
    branch_code: ?*const branch.Program = null,
    checked_body: bool = false,
    scope: *Scope,
    loc: SrcRef.Optional,
    /// where it's defined as it was written: through the macros that made it
    def_at: SrcRef.Optional = .{},
    /// its parameters', result's and body's text, once it's needed
    span: ?Span = null,
    /// when it was made: an @unbind after this doesn't hide a name from it
    seq: u64 = 0,
    expansions: expansion.Policy = .unchecked,
    private_template: ?bool = null,
    is_macro: bool = false,
    cache: std.StringHashMapUnmanaged(Cached) = .empty,
    versions: std.StringHashMapUnmanaged(*Version) = .empty,
};

/// A runtime function: its IR and the type of each register.
pub const Extern = struct { name: []const u8, ver: *Version };

pub const Version = struct {
    coroutine: bool = false,
    framed: ?*@import("regframe.zig").Frame = null,
    id: u32,
    func: ?*Function,
    args: []const Type,
    ret: Type,
    /// each node with where in the source the code it came from is written
    ir: List(irm.Ir) = .empty,
    regs: List(Type) = .empty,
    addresses: storage_map.Space = .{},
    done: bool = false,
    loops: u32 = 0,
    /// an inlined call's own: a function of its own, whose code goes where
    /// it's called, into base's
    base: ?*Version = null,
    /// an @any() result's: the type its result has until its body gives it,
    /// as @this() is a struct's before its block is done
    pending: ?TypeIdx = null,
    /// registers that have that type, where they are: they get the real one
    suspend_literals: List(Val) = .empty,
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

/// A name interned once: scopes and lookups compare these, not strings.
pub const Sym = u32;

/// SrcRef is just where an id was written: hash its fields directly rather
/// than through autoHash's generic byte hashing.
const RefCtx = struct {
    pub inline fn hash(_: RefCtx, r: SrcRef) u64 {
        var x = @as(u64, @intFromPtr(r.src)) ^ ((@as(u64, r.off) << 32 | r.len) *% 0x9e3779b97f4a7c15);
        x ^= x >> 33;
        x *%= 0xff51afd7ed558ccd;
        x ^= x >> 33;
        return x;
    }
    pub inline fn eql(_: RefCtx, a: SrcRef, b: SrcRef) bool {
        return a.src == b.src and a.off == b.off and a.len == b.len;
    }
};

/// One binding in a scope. Bindings are allocated once and scopes refer to
/// them by pointer, so a flattened visible table can be copied or shadowed
/// without moving the binding itself.
const Binding = struct {
    sym: Sym,
    name: []const u8,
    val: ?Val,
    owner: *Scope,
    history: ?*Hidden = null,

    // Unbinding ends a name's visibility. The storage and older closures survive.
    const Hidden = struct {
        val: Val,
        until: u64,
        rebound: ?u64 = null,
        older: ?*Hidden,
    };

    fn at(b: *const Binding, seen: ?u64) ?Val {
        const seq = seen orelse return b.val;
        var v = b.val;
        var it = b.history;
        while (it) |h| : (it = h.older) {
            if (seq >= h.until) return if (h.rebound != null and seq >= h.rebound.?) v else null;
            v = h.val;
        }
        return v;
    }
};

/// A flattened map from symbol to the nearest visible binding. A child scope
/// shares its parent's table until it binds its own name; then the table is
/// copied once and updated in place. An expected lookup is one hash probe.
const Visible = struct {
    slots: []?*Binding = &.{},
    len: u32 = 0,

    inline fn hash(sym: Sym) usize {
        var x: usize = @as(usize, sym) *% 2654435761;
        x ^= x >> 16;
        return x;
    }

    inline fn findSlot(self: *const Visible, sym: Sym) usize {
        const mask = self.slots.len - 1;
        var i = hash(sym) & mask;
        while (true) {
            const b = self.slots[i] orelse return i;
            if (b.sym == sym) return i;
            i = (i + 1) & mask;
        }
    }

    pub inline fn get(self: *const Visible, sym: Sym) ?*Binding {
        if (self.slots.len == 0) return null;
        const mask = self.slots.len - 1;
        var i = hash(sym) & mask;
        while (true) {
            const b = self.slots[i] orelse return null;
            if (b.sym == sym) return b;
            i = (i + 1) & mask;
        }
    }

    fn grow(self: *Visible, a: Allocator, cap: usize) !void {
        const old = self.slots;
        const ns = try a.alloc(?*Binding, cap);
        @memset(ns, null);
        self.slots = ns;
        for (old) |maybe| {
            const b = maybe orelse continue;
            var i = hash(b.sym) & (cap - 1);
            while (ns[i] != null) i = (i + 1) & (cap - 1);
            ns[i] = b;
        }
    }

    inline fn put(self: *Visible, a: Allocator, b: *Binding) !void {
        if (self.slots.len == 0) try self.grow(a, 16);
        var pos = self.findSlot(b.sym);
        if (self.slots[pos] != null) {
            self.slots[pos] = b;
            return;
        }
        if ((self.len + 1) * 4 > self.slots.len * 3) {
            try self.grow(a, self.slots.len * 2);
            pos = self.findSlot(b.sym);
        }
        self.slots[pos] = b;
        self.len += 1;
    }
};

pub const Scope = struct {
    parent: ?*Scope,
    /// own bindings in declaration order, for struct layout and @fieldname
    entries: List(*Binding) = .empty,
    /// all bindings visible from here, flattened and hash indexed by Sym
    visible: *Visible,
    owns_visible: bool = false,
    kind: Kind,
    this: ?TypeIdx = null,
    ret: ?Type = null,
    dir: []const u8,
    /// a function's scope: when the function was made
    seen: ?u64 = null,
    /// a struct's block: the storage it makes, compile-time memory from
    /// alloc on and body's registers from regs on. its fields are views of that
    own: ?struct { alloc: u64, body: ?*Version, regs: usize } = null,
    pub const Kind = enum { root, file, block, func };
    pub inline fn ownBinding(s: *const Scope, sym: Sym) ?*Binding {
        for (s.entries.items) |b| if (b.sym == sym) return b;
        return null;
    }
    pub fn ownVal(s: *const Scope, sym: Sym) ?Val {
        const b = s.ownBinding(sym) orelse return null;
        return b.val;
    }
};

pub const Arg = union(enum) { ast: Ast, val: Val };

pub const Tag = enum { eval, bargs, call, block, ifs, compiled, loop, quote, file, compiles, apply, method, ccall, root_done };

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
    builtin: ?B = null,
    fn_ns: std.AutoArrayHashMapUnmanaged(*Function, struct { ns: u64 = 0, n: u64 = 0 }) = .empty,
    top_ns: u64 = 0,
    /// Calls by execution mode, and hits in the two caches.
    modes: [5]u64 = @splat(0),
    ct_hits: u64 = 0,
    macro_hits: u64 = 0,

    pub fn report(p: *Prof, s: *State, w: *std.Io.Writer) !void {
        const ms = struct {
            fn f(ns: u64) f64 {
                return @as(f64, @floatFromInt(ns)) / 1e6;
            }
        }.f;
        if (s.engine.mode != .ast) {
            const e = &s.engine;
            try w.print("comptime IR: {d} programs, {d} interpreted, {d:.3} ms preparing, {d:.3} ms executing\n", .{
                e.compiled, e.interpreted, ms(e.prepare_ns), ms(e.run_ns),
            });
            try w.print("IR generation: {d:.3} ms lowering, {d:.3} ms preparing instructions, {d} bytes of frames, {d} retries\n", .{
                ms(e.lower_ns), ms(e.codegen_ns), e.frame_bytes, e.retries,
            });
        }
        try w.print("evaluator: {d} steps, {d:.1} ms\n\nby frame:\n", .{ p.steps, ms(p.total_ns) });
        inline for (@typeInfo(Tag).@"enum".field_names, 0..) |fname, k| if (p.tag_n[k] != 0)
            try w.print("  {s:<10} {d:>9.1} ms {d:>10} steps\n", .{ fname, ms(p.tag_ns[k]), p.tag_n[k] });
        try w.print("\ncalls: macro {d} ({d} cached), inline {d}, compile-time {d} ({d} cached), interpreted {d}, runtime {d}\n", .{ p.modes[0], p.macro_hits, p.modes[1], p.modes[2], p.ct_hits, p.modes[3], p.modes[4] });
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
            const name = if (func.def_at.get() orelse func.loc.get()) |at| switch (at.src.*) {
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
    // Ordinary calls borrow the original syntax. Synthesized calls can mix
    // syntax with arguments that have already been evaluated.
    pub const Args = union(enum) {
        syntax: []const Ast,
        mixed: []const Arg,

        pub fn len(args: Args) usize {
            return switch (args) {
                .syntax => |xs| xs.len,
                .mixed => |xs| xs.len,
            };
        }

        pub fn get(args: Args, i: usize) Arg {
            return switch (args) {
                .syntax => |xs| .{ .ast = xs[i] },
                .mixed => |xs| xs[i],
            };
        }
    };

    func: *Function,
    args: Args,
    callee: *Scope,
    caller: *Scope,
    ccx: ?*Version,
    expansion_cache: ?*expansion.Cache = null,
    direct_macro: bool = false,
    prepared: ?*const branch.Program = null,
    lowered_args: bool = false,
    declaring: bool = false,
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
    runtime_arg: SrcRef.Optional = .{},
    /// a @var() parameter's element type, and what it has taken so far
    rest: ?Type = null,
    rest_items: List(Ast) = .empty,
};
pub const Deferred = struct { node: Ast, slot: ?*Ast };
pub const BlockSt = struct {
    probe: ?*ctor_plan.Probe = null,
    tail: ?*const ctor_plan.Tail = null,
    functions: usize = 0,
    items: []const Ast,
    i: usize = 0,
    defers: List(Deferred) = .empty,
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
    plan: *const quote.Plan,
    input_src: SrcRef.Optional = .{},
    results: []Ast,
    k: usize = 0,
};
/// Bindings and initialization belong to the constructor, separate from layout.
const StructConstructor = struct {
    examined: bool = false,
    tail: ?*const ctor_plan.Tail = null,
    namespace: *Scope,
    function: *Function,
    // One binding per allocation for locating its source under interpretation.
    sources: []const usize = &.{},
    ready: bool = false,
};
pub const FileSt = struct { path: []const u8, items: []const Ast, i: usize = 0 };
/// @compiles, and @typeof: what's evaluated leaves no runtime code
pub const CompSt = struct { mark: storage_map.Mark, ir_len: usize, regs_len: usize, loops: u32, arg: Ast, typeof: bool = false };
pub const ApplySt = struct { f: Val, items: []const Ast, out: List(Ast) = .empty, k: usize = 0 };
pub const BargsSt = struct { b: B, args: []const Ast, syntax: u32 = 0, k: usize = 0 };
pub const MethodSt = struct { name: []const u8, args: []const Ast };
/// a call through a @fnptr: args are what's evaluated first
pub const CcallSt = struct { args: []const Ast, k: usize = 0, fp: Val };

pub const P = union(enum) {
    none,
    call: *CallSt,
    blk: *BlockSt,
    ifs: *IfSt,
    compiled: branch.Frame,
    loop: *LoopSt,
    quote: QuoteSt,
    file: *FileSt,
    comp: *CompSt,
    apply: *ApplySt,
    bargs: BargsSt,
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
            .nil, .val, .id => if (State.srcOf(node)) |x| {
                if (!self.inFile(x)) return;
                lo.* = @min(lo.*, x.off);
                hi.* = @max(hi.*, x.off + x.len);
            },
            .call => |items| for (items) |it| self.extent(it, lo, hi),
        }
    }
};

pub const Frame = struct {
    // node is always the original syntax. Only evaluated positions use the
    // matching slot in a closure's private, incrementally resolved body.
    slot: ?*Ast = null,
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
    unbind: ?struct { scope: *Scope, sym: Sym, name: []const u8 } = null,

    fn childSlot(f: *const Frame, k: usize) ?*Ast {
        const slot = f.slot orelse return null;
        // stEval made this call slice private before dispatching the call.
        std.debug.assert(slot.call.ptr != f.node.call.ptr);
        return @constCast(&slot.call[k]);
    }

    pub fn argSlot(f: *const Frame, args: []const Ast, k: usize) ?*Ast {
        // Flattened, applied and synthesized arguments have no matching slot.
        if (f.slot == null or f.node != .call or f.node.call.len == 0 or
            args.ptr != f.node.call[1..].ptr) return null;
        return f.childSlot(k + 1);
    }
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
            .nil, .val, .id => if (State.srcOf(node)) |x| {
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
        .root, .file => return false,
    };
    return false;
}

pub const FileEntry = union(enum) { busy, done: Val };

pub const RomReloc = struct { at: u64, target: u64 };
/// a constant in rom holding addresses: placed once compiling is done
pub const Pending = struct { off: u64, t: Type, at: SrcRef.Optional };
/// a block of compile-time memory; seq orders when blocks were made
pub const Alloc = struct { base: usize, len: usize, seq: u64, type: Type };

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
    binding_chunk: []Binding = &.{},
    binding_used: usize = 0,
    visible_chunk: []Visible = &.{},
    visible_used: usize = 0,
    /// the rest of the current chunk, which pages are cut from
    chunk_next: usize = 0,
    chunk_end: usize = 0,
    alloc_seq: u64 = 0,
    frames: List(Frame) = .empty,
    /// the last place emitted IR was written: a node after it in the same place shares it
    last_loc: ?*const SrcRef = null,
    vals: List(Val) = .empty,
    root: *Scope = undefined,
    quotes: std.AutoHashMapUnmanaged(*const Ast, *const quote.Plan) = .empty,
    files: std.StringHashMapUnmanaged(FileEntry) = .empty,
    /// a file's text by its whole path, read in place of what's on disk: an
    /// editor's unsaved buffers
    sources: std.StringHashMapUnmanaged([]const u8) = .empty,
    /// interned names: text -> id, and each source identifier's id once seen
    symbols: std.StringHashMapUnmanaged(Sym) = .empty,
    ref_syms: std.HashMapUnmanaged(SrcRef, Sym, RefCtx, std.hash_map.default_max_load_percentage) = .empty,
    includes: List([]const u8) = .empty,
    /// what the includes declare: C types, for @c(type, X) and @opaqueType
    cinfo: cinfo.CInfo = .{},
    /// the zig whose `zig cc` compiles the C
    zig: []const u8 = "zig",
    wherefrom: std.AutoHashMapUnmanaged(TypeIdx, u32) = .empty,
    /// structs whose blocks are running, and their scopes
    constructors: std.AutoHashMapUnmanaged(TypeIdx, StructConstructor) = .empty,
    /// @any() results still being worked out, and whose
    pending: std.AutoHashMapUnmanaged(TypeIdx, *Version) = .empty,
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
    probe: ?*ctor_plan.Probe = null,
    /// --profile: where the evaluator's time goes
    prof: ?*Prof = null,
    engine: @import("execution.zig").Engine = .{},
    /// Isolated speculative lowering for the compile-time IR backend.
    building_ir: bool = false,
    serial: u32 = 0,
    /// orders functions being made and names being unbound
    seq: u64 = 0,
    init: *Version = undefined,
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
        for (opnames) |o|
            try s.bind(s.root, o[0], try s.builtinVal(o[1]), null);
        s.init = try s.newVersion(null, &.{}, s.mk(.void));
        return s;
    }

    // ------------------------------------------------------------ errors

    pub fn fail(self: *State, at: ?SrcRef, comptime f: []const u8, args: anytype) Error {
        self.diag = .{ .msg = std.fmt.allocPrint(self.a, f, args) catch "out of memory", .at = .init(at), .trace = self.trace(at) };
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
            .val => |v| v.src.get(),
            .nil, .id => |r| r,
            .call => |items| for (items) |it| {
                if (it == .id) break it.id;
                if (srcOf(it)) |r| break r;
            } else null,
        };
    }
    pub fn here(self: *State, i: usize) ?SrcRef {
        return srcOf(self.frames.items[i].node);
    }

    // ------------------------------------------------------------ types

    pub inline fn mk(_: *State, raw: TypeIdx) Type {
        return .{ .raw = raw };
    }
    pub inline fn levels(self: *State, t: Type) []const Decor {
        return self.types.levels(t);
    }
    pub fn withLevels(self: *State, t: Type, lv: []const Decor) Error!Type {
        return self.types.withLevels(self.a, t, lv);
    }
    pub fn withComptime(self: *State, t: Type, enabled: bool) Error!Type {
        const lv = self.levels(t);
        if (lv[0].@"comptime" == enabled) return t;
        if (lv.len == 1) {
            var base = lv[0];
            base.@"comptime" = enabled;
            return self.withLevels(t, &.{base});
        }
        const n = try self.a.dupe(Decor, lv);
        n[0].@"comptime" = enabled;
        return self.withLevels(t, n);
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
    pub inline fn isPtr(self: *State, t: Type) bool {
        return t.decorators.decor != 0 and self.levels(t).len > 1;
    }
    /// whether t is compile time, or leads to what is through its addresses
    pub fn reachesCt(self: *State, t: Type, depth: u8) Error!bool {
        if (self.isCt(t)) return true;
        // a type pointing back at itself: what's past here was looked at
        if (depth > 8) return false;
        if (self.isPtr(t)) return self.reachesCt(try self.pointee(t), depth + 1);
        if (self.entry(t)) |e| switch (e) {
            .coroutine => |c| for (self.versions.items[c.version].framed.?.fields) |field| {
                if (try self.reachesCt(field.T, depth + 1)) return true;
            },
            .arr => |a| return self.reachesCt(a.elem, depth + 1),
            .@"struct" => |st| {
                for (st.storage) |storage| {
                    if (try self.reachesCt(storage.type, depth + 1)) return true;
                }
                for (st.members) |m| {
                    if (m.offset != null and try self.reachesCt(m.type, depth + 1)) return true;
                }
            },
            else => {},
        };
        return false;
    }
    pub fn pointee(self: *State, t: Type) Error!Type {
        const lv = self.levels(t);
        var r = try self.withLevels(t, lv[1..]);
        r.decorators.@"&" = false;
        return r;
    }
    pub fn ptrTo(self: *State, t: Type) Error!Type {
        const lv = self.levels(t);
        const n = try self.a.alloc(Decor, lv.len + 1);
        n[0] = .{ .@"*" = .default };
        @memcpy(n[1..], lv);
        var r = try self.withLevels(t, n);
        r.decorators.@"&" = false;
        return r;
    }
    pub inline fn deref(t: Type) Type {
        var r = t;
        r.decorators.@"&" = false;
        return r;
    }
    /// without what only says how a value is held: &, comptime, and the
    /// const/volatile of its own level
    pub fn unq(self: *State, t: Type) Error!Type {
        var r = deref(t);
        if (t.decorators.decor == 0) return r;
        const lv = self.levels(t);
        if (lv.len == 1) {
            r.decorators.decor = 0;
            return r;
        }
        if (lv[0].@"comptime" or lv[0].@"const" or lv[0].@"volatile") {
            const n = try self.a.dupe(Decor, lv);
            n[0].@"comptime" = false;
            n[0].@"const" = false;
            n[0].@"volatile" = false;
            r = try self.withLevels(r, n);
        }
        return r;
    }
    pub inline fn teq(a: Type, b: Type) bool {
        return a.raw == b.raw and
            a.decorators.@"&" == b.decorators.@"&" and a.decorators.rest == b.decorators.rest and a.decorators.decor == b.decorators.decor;
    }
    pub fn plainIs(self: *State, t: Type, raw: TypeIdx) bool {
        return teq(t, self.mk(raw));
    }
    /// only ever known while compiling
    pub fn isCt(self: *State, t: Type) bool {
        if (t.raw.get_comptime() != null) return true;
        if (t.decorators.decor != 0 and self.levels(t)[0].@"comptime") return true;
        // an array or struct holding what's only known while compiling is too
        if (self.entry(t)) |e| switch (e) {
            .arr => |a| return self.isCt(a.elem),
            .@"struct" => |st| {
                for (st.storage) |storage| {
                    if (self.isCt(storage.type)) return true;
                }
                for (st.members) |m| {
                    if (m.offset != null and self.isCt(m.type)) return true;
                }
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
        r = try self.withComptime(r, false);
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
        return t.layout(&self.types) catch {
            // what C has the layout of: asked for now, then again
            if (try self.cLayout(t, 0)) if (t.layout(&self.types)) |l| return l else |_| {};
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
            .@"struct" => |st| {
                for (st.storage) |slot| {
                    if (try self.cLayout(slot.type, depth + 1)) changed = true;
                }
                for (st.members) |m| {
                    if (m.offset != null and try self.cLayout(m.type, depth + 1)) changed = true;
                }
            },
            .fnptr, .coroutine => {},
        }
        if (changed) self.types.relayout(t.raw);
        return changed;
    }
    pub fn size(self: *State, t: Type) Error!usize {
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
            .@"struct", .coroutine => unreachable,
        }
        if (self.interned.get(key.items)) |t| return t;
        const t = try self.types.add(self.a, e);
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

    pub const Field = struct { owner: TypeIdx, T: Type, m: *const TypeMap.StructMember, index: usize };
    pub fn member(self: *State, t: Type, name: []const u8) Error!?Field {
        const e = self.entry(t) orelse return null;
        // C's: what it's made of is C's to say
        if (e == .@"opaque") return self.cinfo.member(self, t, name, 0);
        if (e != .@"struct") return null;
        for (e.@"struct".members, 0..) |*m, k| {
            if (std.mem.eql(u8, m.name, name)) return .{ .owner = t.raw, .T = m.type, .m = m, .index = k };
        }
        return null;
    }
    pub fn memberAt(self: *State, t: Type, k: usize) Error!?Field {
        const e = self.entry(t) orelse return null;
        if (e == .@"opaque") return self.cinfo.member(self, t, null, k);
        if (e != .@"struct" or k >= e.@"struct".members.len) return null;
        return self.member(t, e.@"struct".members[k].name);
    }

    // ------------------------------------------------------------ values

    /// Zeroed compile-time storage, tracked by its original allocation type.
    fn memTyped(self: *State, n: usize, t: Type) Error![*]u8 {
        var rec: Alloc = .{ .base = 0, .len = n, .seq = self.alloc_seq, .type = t };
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
    pub inline fn rd(comptime X: type, v: Val) *X {
        return @ptrCast(@alignCast(v.loc.mem));
    }
    pub fn newMem(self: *State, t: Type) Error!Val {
        const bytes = try self.memTyped(try self.size(t), deref(t));
        return .{ .T = t, .loc = .{ .mem = bytes } };
    }
    pub fn of(self: *State, t: Type, comptime X: type, x: X) Error!Val {
        // X is the compile-time representation of t. Its size is already
        // known, even for the many temporary asts made during expansion.
        const v: Val = .{ .T = t, .loc = .{ .mem = try self.memTyped(@sizeOf(X), deref(t)) } };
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
        const t = try self.withComptime(self.mk(.bool), true);
        return self.of(t, u8, @intFromBool(b));
    }
    pub fn builtinVal(self: *State, b: B) Error!Val {
        return self.of(self.mk(.builtin), B, b);
    }
    pub fn astVal(self: *State, x: Ast) Error!Val {
        return self.of(self.mk(.ast), Ast, x);
    }
    pub fn smallInt(self: *State, mag: u64, positive: bool) Error!Val {
        const i: CtInt = .{
            .data = .{ .limb = mag },
            .meta = if (mag != 0 and !positive) CtInt.is_neg else 0,
        };
        return self.of(self.mk(.int), CtInt, i);
    }
    pub fn intVal(self: *State, x: BigConst) Error!Val {
        if (x.limbs.len == 0) return self.smallInt(0, true);
        if (x.limbs.len == 1) if (std.math.cast(u64, x.limbs[0])) |mag|
            return self.smallInt(mag, x.positive or mag == 0);
        const p = try self.a.create(BigConst);
        p.* = x;
        return self.of(self.mk(.int), CtInt, .{
            .data = .{ .big = p },
            .meta = CtInt.is_big,
        });
    }
    pub fn intOf(self: *State, x: anytype) Error!Val {
        switch (@typeInfo(@TypeOf(x))) {
            .int => |info| switch (info.signedness) {
                .signed => if (info.bits <= 127) {
                    const v: i128 = @intCast(x);
                    const neg = v < 0;
                    const mag: u128 = @intCast(if (neg) -v else v);
                    if (std.math.cast(u64, mag)) |m| return self.smallInt(m, !neg);
                },
                .unsigned => if (info.bits <= 64) {
                    return self.smallInt(@intCast(x), true);
                },
            },
            .comptime_int => {
                if (x >= 0) {
                    if (x <= std.math.maxInt(u64)) return self.smallInt(@intCast(x), true);
                } else if (-x <= std.math.maxInt(u64)) {
                    return self.smallInt(@intCast(-x), false);
                }
            },
            else => {},
        }
        var m = try BigM.init(self.a);
        try m.set(x);
        return self.intVal(m.toConst());
    }
    pub fn fnVal(self: *State, id: u32) Error!Val {
        return self.of(self.mk(.Fn), u32, id);
    }
    pub fn strType(self: *State, n: usize) Error!Type {
        return self.withComptime(try self.arrOf(n, self.mk(.uchar)), true);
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
        if (v.T.raw != .type or self.isPtr(v.T))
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
    pub inline fn rdInt(v: Val) BigConst {
        const i = rd(CtInt, v);
        if (i.meta & CtInt.is_big != 0) {
            const b = i.data.big.*;
            if (b.limbs.len == 0) return .{ .limbs = &zero_limbs, .positive = true };
            return b;
        }
        const mag = i.data.limb;
        if (mag == 0) return .{ .limbs = &zero_limbs, .positive = true };
        const limb: *const std.math.big.Limb = @ptrCast(&i.data.limb);
        return .{
            .limbs = limb[0..1],
            .positive = (i.meta & CtInt.is_neg) == 0,
        };
    }
    pub inline fn smallIntVal(v: Val) ?i128 {
        const i = rd(CtInt, v);
        if (i.meta & CtInt.is_big != 0) return null;
        const mag: i128 = @intCast(i.data.limb);
        return if (i.meta & CtInt.is_neg != 0) -mag else mag;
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
        const t = deref(v.T);
        if (t.raw == .int and !self.isPtr(t)) if (smallIntVal(v)) |x|
            if (x >= 0 and x <= std.math.maxInt(usize)) return @intCast(x);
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
        try ver.body().addresses.slots.append(self.a, .{});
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
            if (func.span == null) {
                const params: Ast = .{ .call = func.params };
                const nodes: []const Ast = if (func.ret) |ret| &.{ params, ret, func.body } else &.{ params, func.body };
                func.span = try Span.of(self.a, .{ .call = nodes });
            }
            if (r == null or func.span == null or !func.span.?.has(r.?)) r = func.def_at.get() orelse r;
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
                    break :blk srcOf(st.defers.items[st.di].node) orelse continue;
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
            .coroutine => |c| for (self.versions.items[c.version].framed.?.fields) |field| {
                if (self.holdsPtr(field.T)) return true;
            },
            .arr => |a| return self.holdsPtr(a.elem),
            .@"struct" => |st| {
                for (st.storage) |storage| {
                    if (self.holdsPtr(storage.type)) return true;
                }
                for (st.members) |m| {
                    if (m.offset != null and self.holdsPtr(m.type)) return true;
                }
            },
            else => {},
        };
        return false;
    }
    /// bytes, a known t, in rom. the value is as it is now; what its
    /// addresses point at is put in rom once compiling is done, as it is then
    pub fn romValue(self: *State, bytes: []const u8, t: Type, at: ?SrcRef) Error!u64 {
        const top = try self.romOf(bytes);
        if (self.holdsPtr(t)) try self.rom_pending.append(self.a, .{ .off = top, .t = t, .at = .init(at) });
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
                .coroutine => |c| for (self.versions.items[c.version].framed.?.fields) |field| {
                    if (self.holdsPtr(field.T)) try work.append(self.a, .{ .off = w.off + field.off, .t = field.T });
                },
                .arr => |a| if (self.holdsPtr(a.elem)) {
                    const n = try self.size(a.elem);
                    for (0..a.len) |k| try work.append(self.a, .{ .off = w.off + k * n, .t = a.elem });
                },
                .@"struct" => |st| {
                    for (st.storage) |storage| {
                        if (self.holdsPtr(storage.type)) try work.append(self.a, .{ .off = w.off + storage.offset, .t = storage.type });
                    }
                    for (st.members) |m| {
                        const off = m.offset orelse continue;
                        if (self.holdsPtr(m.type)) try work.append(self.a, .{ .off = w.off + off, .t = m.type });
                    }
                },
                else => {},
            }
        }
    }
    /// puts what every constant's addresses point at in rom, as it is now:
    /// runtime code reading compile-time memory through an address sees
    /// it as it is once compiling is done
    pub fn placeAddresses(self: *State) Error!void {
        for (self.rom_pending.items) |x| try self.romPlace(x.off, x.t, x.at.get());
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
                const space = &ver.body().addresses;
                if ((try self.size(t)) == @sizeOf(usize)) space.define(d, space.load(space.get(r.r)));
                try self.emit(ver, .{ .mov = .{ .kind = cir.MOV_PV, .l = r.r, .r = d, .size = try self.size(t) } });
                return d;
            },
            .mem => |m| {
                // a known compile-time value is a constant at runtime
                const rt = try self.rtType(t);
                try self.checkRuntime(rt, at);
                const n = try self.size(rt);
                const d = try self.newReg(ver, rt);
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
        const space = &ver.body().addresses;
        space.define(d, try space.addressOf(self.a, r));
        try self.emit(ver, .{ .ldp = .{ .l = r, .d = d } });
        return d;
    }
    pub fn castReg(self: *State, ver: *Version, r: Reg, t: Type) Error!Reg {
        const d = try self.newReg(ver, t);
        const from = ver.body().regs.items[r];
        const addr = ver.body().addresses.get(r);
        if (addr.origin != .unknown and (self.isPtr(t) or self.isCInt(t)) and
            (try self.size(t)) >= @sizeOf(usize) and (try self.size(from)) >= @sizeOf(usize))
            ver.body().addresses.define(d, addr);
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
        const ot = try self.withComptime(self.mk(.ulonglong), true);
        const o = try self.constReg(ver, ot, @intCast(off));
        const s = try self.newReg(ver, try self.ptrTo(self.mk(.uchar)));
        ver.body().addresses.define(s, ver.body().addresses.get(p).add(off));
        try self.emit(ver, .{ .math = .{ .op = cir.MathKind_add, .l = bp, .r = o, .d = s } });
        return regVal(ver, try self.castReg(ver, s, pt), ft, true);
    }

    // ------------------------------------------------------------ scopes

    pub fn newScope(self: *State, parent: ?*Scope, kind: Scope.Kind, dir: []const u8) Error!*Scope {
        const s = try self.a.create(Scope);
        if (parent) |p| {
            s.* = .{ .parent = p, .visible = p.visible, .kind = kind, .dir = dir };
        } else {
            const v = try self.newVisible();
            v.* = .{};
            s.* = .{ .parent = null, .visible = v, .owns_visible = true, .kind = kind, .dir = dir };
        }
        return s;
    }
    fn newVisible(self: *State) Error!*Visible {
        if (self.visible_used == self.visible_chunk.len) {
            self.visible_chunk = try self.a.alloc(Visible, 256);
            self.visible_used = 0;
        }
        const v = &self.visible_chunk[self.visible_used];
        self.visible_used += 1;
        return v;
    }
    fn newBinding(self: *State) Error!*Binding {
        if (self.binding_used == self.binding_chunk.len) {
            self.binding_chunk = try self.a.alloc(Binding, 256);
            self.binding_used = 0;
        }
        const b = &self.binding_chunk[self.binding_used];
        self.binding_used += 1;
        return b;
    }
    pub fn child(self: *State, s: *Scope, kind: Scope.Kind) Error!*Scope {
        return self.newScope(s, kind, s.dir);
    }
    pub fn symOf(self: *State, name: []const u8) Error!Sym {
        if (self.symbols.get(name)) |sym| return sym;
        const sym: Sym = @intCast(self.symbols.count());
        try self.symbols.put(self.a, name, sym);
        return sym;
    }
    pub fn symOfRef(self: *State, r: SrcRef) Error!Sym {
        if (self.ref_syms.get(r)) |sym| return sym;
        const sym = try self.symOf(r.gets());
        try self.ref_syms.put(self.a, r, sym);
        return sym;
    }
    /// what name is bound to from s. a name hidden by @unbind is hidden from
    /// functions made after the @unbind, not from the ones made before it
    pub fn findAt(s: *Scope, sym: Sym, seq: ?u64) ??Val {
        return findWithOwner(s, sym, seq, null);
    }

    fn findWithOwner(s: *Scope, sym: Sym, seq: ?u64, owner: ?**Scope) ??Val {
        if (s.visible.get(sym)) |b| if (b.history == null) {
            if (owner) |out| out.* = b.owner;
            return b.val;
        };
        // Walk past function boundaries to find the applicable lexical time.
        // A miss can also be a name added after the visible table was copied.
        var seen = seq;
        var it: ?*Scope = s;
        while (it) |sc| : (it = sc.parent) {
            if (sc.ownBinding(sym)) |b| {
                if (owner) |out| out.* = sc;
                return b.at(seen);
            }
            if (sc.seen) |t| seen = t;
        }
        return null;
    }
    pub fn findName(self: *State, s: *Scope, name: []const u8) Error!??Val {
        return findAt(s, try self.symOf(name), null);
    }
    /// Constructor parameters belong to the same version as the body.
    fn outsideBlock(s: *Scope, sym: Sym, v: Val) bool {
        var it: ?*Scope = s;
        while (it) |sc| : (it = sc.parent) {
            if (sc.ownBinding(sym) != null) return false;
            if (sc.own) |own|
                return own.body != v.loc.reg.ver.body();
        }
        return false;
    }
    pub fn lookup(self: *State, s: *Scope, name: []const u8, at: ?SrcRef) Error!Val {
        if (name.len > 1 and name[0] == '@') return self.builtinVal(builtinNamed(name[1..]) orelse
            return self.fail(at, "{s} isn't a builtin", .{name}));
        const v = findAt(s, try self.symOf(name), null) orelse return self.fail(at, "`{s}` isn't bound", .{name});
        return v orelse self.fail(at, "`{s}` isn't bound", .{name});
    }
    pub fn bind(self: *State, s: *Scope, name: []const u8, v: Val, at: ?SrcRef) Error!void {
        return self.bindSym(s, try self.symOf(name), name, v, at);
    }
    pub fn bindId(self: *State, s: *Scope, r: SrcRef, v: Val, at: ?SrcRef) Error!void {
        return self.bindSym(s, try self.symOfRef(r), r.gets(), v, at);
    }
    fn ownBound(s: *Scope, sym: Sym) ?*Binding {
        if (s.entries.items.len <= 4) {
            for (s.entries.items) |b| if (b.sym == sym) return b;
            return null;
        }
        if (s.visible.get(sym)) |b| if (b.owner == s) return b;
        return null;
    }
    fn visOwn(self: *State, s: *Scope) Error!void {
        if (s.owns_visible) return;
        const old = s.visible;
        const v = try self.newVisible();
        v.* = .{ .len = old.len };
        if (old.slots.len != 0) v.slots = try self.a.dupe(?*Binding, old.slots);
        s.visible = v;
        s.owns_visible = true;
    }
    fn bindSym(self: *State, s: *Scope, sym: Sym, name: []const u8, v: Val, at: ?SrcRef) Error!void {
        if (self.probe) |p| try p.bind(self, s, sym, v);
        if (ownBound(s, sym)) |b| {
            if (b.val != null)
                return self.fail(at, "`{s}` is already bound in this scope", .{name});
            self.seq += 1;
            b.history.?.rebound = self.seq;
            b.val = v;
            if (v.loc == .mem and !self.isPtr(v.T) and v.T.raw == .Fn)
                if (!self.fn_names.contains(rd(u32, v).*)) try self.fn_names.put(self.a, rd(u32, v).*, name);
            return;
        }
        const b = try self.newBinding();
        b.* = .{ .sym = sym, .name = name, .val = v, .owner = s };
        try s.entries.append(self.a, b);
        try self.visOwn(s);
        try s.visible.put(self.a, b);
        if (v.loc == .mem and !self.isPtr(v.T) and v.T.raw == .Fn)
            if (!self.fn_names.contains(rd(u32, v).*)) try self.fn_names.put(self.a, rd(u32, v).*, name);
    }
    pub fn hideBound(self: *State, s: *Scope, sym: Sym, name: []const u8) Error!void {
        if (self.probe) |p| p.unbind(self, s, sym);
        const found = State.findAt(s, sym, null) orelse return self.fail(null, "`{s}` isn't bound", .{name});
        const val = found orelse return self.fail(null, "`{s}` isn't bound", .{name});
        self.seq += 1;
        const existing = ownBound(s, sym);
        const b = existing orelse try self.newBinding();
        if (existing == null) b.* = .{ .sym = sym, .name = name, .val = null, .owner = s };
        b.history = try self.new(Binding.Hidden, .{ .val = val, .until = self.seq, .older = b.history });
        b.val = null;
        if (existing != null) return;
        try s.entries.append(self.a, b);
        try self.visOwn(s);
        try s.visible.put(self.a, b);
    }
    pub fn builtinNamed(name: []const u8) ?B {
        return std.meta.stringToEnum(B, name);
    }

    // ------------------------------------------------------------ frames

    pub inline fn fr(self: *State, i: usize) *Frame {
        return &self.frames.items[i];
    }
    pub fn push(self: *State, f: Frame) Error!void {
        var x = f;
        x.base = @intCast(self.vals.items.len);
        try self.frames.append(self.a, x);
    }
    pub fn pushEval(self: *State, node: Ast, scope: *Scope, cx: ?*Version) Error!void {
        return self.pushSlot(node, scope, cx, null);
    }

    pub fn pushSlot(self: *State, node: Ast, scope: *Scope, cx: ?*Version, slot: ?*Ast) Error!void {
        // A compile-time atom finishes immediately. There is no register
        // to materialize and no frame to resume. Keep the frame for Seen.
        if (cx == null and node != .call and self.seen == null)
            return self.vals.append(self.a, try self.atom(node, scope, self.frames.items.len, slot));
        try self.push(.{ .tag = .eval, .node = node, .slot = slot, .scope = scope, .cx = cx, .base = 0 });
    }
    pub fn finish(self: *State, i: usize, v0: Val) Error!void {
        std.debug.assert(i == self.frames.items.len - 1);
        if (self.seen != null) try self.note(self.fr(i).node, v0);
        var v = v0;
        // in a function's code a runtime-typed value is runtime: one
        // register, made where it's worked out, not compile-time bytes copied
        // out again at each use.
        const f = self.fr(i);
        if (f.cx) |ver| if (ver.body() != self.init and v.loc == .mem and inFunction(f.scope) and
            !v.T.decorators.@"&" and !try self.reachesCt(v.T, 0) and try self.size(v.T) != 0)
        {
            v = regVal(ver, try self.materialize(ver, v, srcOf(f.node)), v.T, false);
        };
        if (f.unbind) |u| try self.hideBound(u.scope, u.sym, u.name);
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
    pub inline fn pop(self: *State) Val {
        return self.vals.pop().?;
    }
    pub inline fn become(self: *State, i: usize, tag: Tag, p: P) void {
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
        self.probe = null;
        var i = self.frames.items.len;
        while (i > depth) {
            i -= 1;
            const f = self.fr(i);
            if (f.tag == .call and f.p.call.mode == .ver and f.p.call.vscope != null and !f.p.call.ver.?.done)
                _ = f.p.call.func.versions.remove(f.p.call.key);
            if (f.tag == .call and f.p.call.declaring) _ = self.constructors.remove(f.p.call.R.raw);
            if (f.tag == .compiles and !f.p.comp.typeof) {
                const st = f.p.comp;
                if (f.cx) |ver| {
                    ver.body().ir.items.len = st.ir_len;
                    ver.body().regs.items.len = st.regs_len;
                    ver.body().addresses.restore(st.mark, st.regs_len);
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
        // A builtin can start and finish in one step, including operators
        // found by name. Nested runs have their own current builtin.
        const outer = p.builtin;
        defer p.builtin = outer;
        p.builtin = if (tag == .bargs) f.p.bargs.b else null;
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
        if (p.builtin) |x| {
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
            .compiled => try branch.step(self, i),
            .loop => try self.stLoop(i),
            .quote => try quote.stQuote(self, i),
            .file => try self.stFile(i),
            .compiles => try self.stCompiles(i),
            .apply => try self.stApply(i),
            .method => try self.stMethod(i),
            .ccall => try self.stCcall(i),
            .root_done => unreachable,
        }
    }

    // ------------------------------------------------------------ eval

    pub inline fn isId(x: Ast, s: []const u8) bool {
        return x == .id and x.id.len == s.len and std.mem.eql(u8, x.id.gets(), s);
    }

    // Bindings introduced since entering this function belong to the current
    // invocation. Only bindings beyond its parameter scope can be captured.
    fn canCapture(scope: *Scope, owner: *Scope) bool {
        var it: ?*Scope = scope;
        while (it) |sc| : (it = sc.parent) {
            if (sc == owner) return false;
            if (sc.kind == .func) return true;
        }
        return false;
    }

    fn atom(self: *State, node: Ast, scope: *Scope, i: usize, slot: ?*Ast) Error!Val {
        return switch (if (slot) |ptr| ptr.* else node) {
            .nil => self.voidVal(),
            .val => |v| blk: {
                if (self.probe) |p| if (node == .id and !(node.id.len > 1 and node.id.gets()[0] == '@'))
                    try p.read(self, scope, node.id, v.value());
                break :blk v.value();
            },
            .id => |r| blk: {
                const name = r.gets();
                if (name.len > 1 and name[0] == '@') {
                    const v = try self.builtinVal(builtinNamed(name[1..]) orelse
                        return self.fail(r, "{s} isn't a builtin", .{name}));
                    if (slot) |ptr| ptr.* = try Ast.fromValue(self.a, v, r);
                    break :blk v;
                }
                const sym = try self.symOfRef(r);
                var owner: *Scope = undefined;
                const found = findWithOwner(scope, sym, null, &owner);
                const v = (found orelse null) orelse return self.fail(r, "`{s}` isn't bound", .{name});
                if (self.probe) |p| try p.read(self, scope, r, v);
                // Constructor bodies cannot capture another function's registers.
                if (v.loc == .reg and outsideBlock(scope, sym, v) and !call.underTypeof(self, i))
                    return self.fail(r, "can't use a runtime value from outside it: `{s}` is outside this struct's block", .{name});
                if (slot) |ptr| {
                    if (v.loc == .mem and canCapture(scope, owner))
                        ptr.* = try Ast.fromValue(self.a, v, r);
                }
                break :blk v;
            },
            .call => unreachable,
        };
    }

    pub fn stEval(self: *State, i: usize) Error!void {
        const f = self.fr(i);
        if (f.step == 0 and f.node == .call) {
            if (f.slot) |slot| if (slot.* != .call) {
                return self.finish(i, try self.atom(slot.*, f.scope, i, slot));
            };
        }
        switch (f.step) {
            0 => switch (f.node) {
                .nil, .id, .val => return self.finish(i, try self.atom(f.node, f.scope, i, f.slot)),
                .call => |source| {
                    if (f.slot) |slot| {
                        if (slot.call.ptr == source.ptr) {
                            try self.privateCall(slot, f.node);
                        } else {
                            // The slot may now contain an inlined expansion.
                            const syntax = slot.call.ptr[slot.call.len];
                            if (syntax.call.ptr != source.ptr and f.site == null)
                                f.site = try Span.of(self.a, f.node);
                            f.node = syntax;
                        }
                    }
                    const items = f.node.call;
                    if (items.len == 0) return self.failN(f.node, "cannot evaluate an empty call", .{});
                    const head_slot = f.childSlot(0);
                    const head = if (head_slot) |ptr| ptr.* else items[0];
                    if (head == .id) {
                        const name = head.id.gets();
                        if (name.len > 1 and name[0] == '@') {
                            const b = builtinNamed(name[1..]) orelse return self.failN(head, "{s} isn't a builtin", .{name});
                            if (head_slot) |ptr| ptr.* = try Ast.fromValue(self.a, try self.builtinVal(b), head.id);
                            return self.startBuiltin(i, b, items[1..]);
                        }
                        if (name.len == 1 and name[0] == '\'') {
                            if (items.len != 2) return self.failN(f.node, "' takes one argument", .{});
                            // A closure owns the plan for its unquoted expressions.
                            return quote.start(self, i, f.childSlot(1) orelse &items[1]);
                        }
                        if (name.len == 1 and name[0] == '`') {
                            if (items.len != 2) return self.failN(f.node, "` takes one argument", .{});
                            self.probe = null;
                            f.step = 2;
                            return self.pushSlot(items[1], f.scope, f.cx, f.childSlot(1));
                        }
                        if ((name.len == 1 and (name[0] == '\\' or name[0] == '^')) or std.mem.eql(u8, name, ".."))
                            return self.failN(f.node, "{s} only means something inside a quote", .{name});
                        if (f.cx == null and self.seen == null)
                            return self.evalCallee(i, try self.atom(head, f.scope, i + 1, head_slot));
                    }
                    if (items[0] != .id) self.probe = null;
                    // An embedded function is already a compile-time callee. Keep
                    // the evaluation frame when the editor needs the head's span.
                    if (head == .val and self.seen == null) {
                        const t = head.val.ty;
                        if ((t.raw == .Fn or t.raw == .builtin) and !self.isPtr(t))
                            return self.evalCallee(i, try self.atom(items[0], f.scope, i + 1, head_slot));
                    }
                    if (head == .call and head.call.len == 3 and head.call[0] == .id) {
                        const hv = findAt(f.scope, try self.symOfRef(head.call[0].id), null);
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
                    return self.pushSlot(items[0], f.scope, f.cx, head_slot);
                },
            },
            1 => return self.evalCallee(i, self.pop()),
            2 => {
                const v = self.pop();
                const x = try self.astOf(v, srcOf(f.node));
                f.step = 0;
                f.slot = null;
                f.node = x;
            },
            3 => {
                const recv = self.pop();
                return self.callReceiver(i, self.pop(), recv);
            },
            else => unreachable,
        }
    }

    pub fn callReceiver(self: *State, i: usize, callee: Val, recv: Val) Error!void {
        const args = try self.a.alloc(Arg, 2);
        args[0] = try self.recvArg(i, recv);
        args[1] = .{ .ast = self.fr(i).node.call[2] };
        return self.callValue(i, callee, args);
    }

    fn evalCallee(self: *State, i: usize, callee: Val) Error!void {
        const f = self.fr(i);
        const items = f.node.call;
        if (callee.T.raw == .builtin and !self.isPtr(callee.T))
            return self.startBuiltin(i, rd(B, callee).*, items[1..]);
        if (callee.T.raw == .Fn and !self.isPtr(callee.T)) {
            // x.name or x = y with . or = overloaded: x is worked out
            // first, once, and the overload gets a fresh name bound to it
            // (a reference stays one), as x:f(args)'s method does, so
            // splicing it twice doesn't do x twice. name and y are as written
            if (items.len == 3 and (isId(items[0], ".") or isId(items[0], "="))) {
                self.probe = null;
                try self.vals.append(self.a, callee);
                f.step = 3;
                return self.pushSlot(items[1], f.scope, f.cx, f.childSlot(1));
            }
            const func = self.functions.items[rd(u32, callee).*];
            if (func.branch_code == null and try expansion.start(self, i, func, items)) return;
            self.probe = null;
            return call.startSyntaxCall(self, i, func, items[1..], false);
        }
        self.probe = null;
        return self.callValue(i, callee, try self.syntaxArgs(items[1..]));
    }

    fn syntaxArgs(self: *State, items: []const Ast) Error![]const Arg {
        const args = try self.a.alloc(Arg, items.len);
        for (items, args) |x, *arg| arg.* = .{ .ast = x };
        return args;
    }

    // A private call owns one extra cell after its operands. Keep the
    // immutable syntax there for nested macros, including after inlining
    // changes the shape of the call. Only the operands are visible as AST.
    fn privateCall(self: *State, slot: *Ast, syntax: Ast) Error!void {
        const n = syntax.call.len;
        const cells = try self.a.alloc(Ast, n + 1);
        @memcpy(cells[0..n], syntax.call);
        cells[n] = syntax;
        slot.* = .{ .call = cells[0..n] };
    }

    pub fn expand(self: *State, i: usize, x: Ast, stable: bool) Error!void {
        const f = self.fr(i);
        // The first call's location applies to the macro's own expansions.
        if (f.site == null) f.site = try Span.of(self.a, f.node);
        if (stable and f.slot != null and self.seen == null and self.probe == null and
            f.slot.?.call[0] == .val)
        {
            if (x == .call) try self.privateCall(f.slot.?, x) else f.slot.?.* = x;
        } else f.slot = null;
        f.node = x;
        self.become(i, .eval, .none);
    }

    pub fn intFromText(self: *State, text: []const u8, at: ?SrcRef) Error!Val {
        if (text.len == 1 and text[0] >= '0' and text[0] <= '9')
            return self.smallInt(text[0] - '0', true);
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
        if (digits.len > 0) {
            var mag: u128 = 0;
            var ok = true;
            for (digits) |ch| {
                const d: u8 = switch (ch) {
                    '0'...'9' => ch - '0',
                    'a'...'f' => ch - 'a' + 10,
                    'A'...'F' => ch - 'A' + 10,
                    else => {
                        ok = false;
                        break;
                    },
                };
                if (d >= base) {
                    ok = false;
                    break;
                }
                mag = mag * base + d;
                if (mag > std.math.maxInt(u64)) {
                    ok = false;
                    break;
                }
            }
            if (ok) return self.smallInt(@intCast(mag), !neg or mag == 0);
        }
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
                if (!self.isPtr(T)) if (self.constructors.get(T.raw)) |ctor| {
                    const func = ctor.function;
                    if (!ctor.ready)
                        return self.fail(at, "cannot call a structure before its layout is complete", .{});
                    return call.startCall(self, i, func, args, false);
                };
                if (args.len != 0) return self.fail(at, "constructing a {f} takes no arguments", .{fmt.fmtT(self, T)});
                return self.finish(i, try ops.construct(self, T, at));
            },
            else => if (self.entry(t) != null and self.entry(t).? == .fnptr) {
                const asts = try self.argAsts(args, at);
                self.become(i, .ccall, .{ .ccall = try self.new(CcallSt, .{ .args = asts, .fp = callee }) });
                return;
            } else if (self.isStructT(t)) {
                if (try self.member(t, "()")) |m| {
                    const fv = try ops.memberOf(self, f.cx, null, m, at);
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
        if (self.probe) |p| p.builtin(self, self.fr(i).scope, b);
        if (self.prof) |p| p.builtin = b;
        const f = self.fr(i);
        switch (b) {
            .@"fn", .coroutine, .structure => {
                const constructor = b == .structure;
                if (constructor) {
                    if (args.len != 2 or args[1] != .call or args[1].call.len == 0 or !isId(args[1].call[0], "{}"))
                        return self.failN(f.node, "@structure takes [params] and a block", .{});
                } else if (args.len != 3) return self.failN(f.node, "@{s} takes [params], a return type and a body", .{@tagName(b)});
                const ps = args[0];
                if (ps != .call or ps.call.len == 0 or !isId(ps.call[0], "[]")) return self.failN(f.node, "@{s}'s parameters are a [] list", .{@tagName(b)});
                for (ps.call[1..]) |p| if (p != .call or p.call.len != 3 or !isId(p.call[0], "as") or p.call[1] != .id)
                    return self.failN(p, "a parameter is `name as T`", .{});
                const func = try self.new(Function, .{
                    .id = @intCast(self.functions.items.len),
                    .coroutine = b == .coroutine,
                    .is_macro = !constructor and args[1] == .call and args[1].call.len == 1 and isId(args[1].call[0], "@inlineast"),
                    .params = ps.call[1..],
                    .ret = if (constructor) null else args[1],
                    .body = args[args.len - 1],
                    .scope = f.scope,
                    .loc = .init(srcOf(f.node)),
                    .def_at = .init(self.written(f.cx)),
                    .seq = self.seq + 1,
                });
                self.seq += 1;
                try self.functions.append(self.a, func);
                if (constructor) return self.declareStructure(i, func);
                return self.finish(i, try self.fnVal(func.id));
            },
            .@"{}" => return self.startBlock(i, args, true),
            .@"if" => {
                if (args.len < 2 or args.len > 3) return self.failN(f.node, "@if takes a condition and one or two branches", .{});
                if (f.cx == null and self.probe == null and f.node == .call and f.node.call.len == args.len + 1 and
                    args.ptr == f.node.call[1..].ptr)
                {
                    if (try branch.expanded(self, i)) return;
                }
                self.become(i, .ifs, .{ .ifs = try self.new(IfSt, .{ .args = args }) });
            },
            .loop => {
                if (args.len != 1) return self.failN(f.node, "@loop takes a body", .{});
                // outside a function there's nothing for it to be: not
                // runtime code, and compile time repeats with functions
                var sc: ?*Scope = f.scope;
                while (sc) |x| : (sc = x.parent) {
                    if (x.kind == .func) break;
                } else return self.failN(f.node, "a loop has to be in a function", .{});
                self.serial += 1;
                self.become(i, .loop, .{ .loop = try self.new(LoopSt, .{ .serial = self.serial }) });
            },
            .thisloop => {
                if (f.cx) |ver| {
                    if (ver.body().loops == 0) return self.failN(f.node, "@thisloop() isn't in a loop", .{});
                    return self.finish(i, try self.intOf(ver.body().loops));
                }
                var k = i;
                while (k > 0) {
                    k -= 1;
                    const g = self.fr(k);
                    if (g.tag == .loop and g.cx == null) return self.finish(i, try self.intOf(g.p.loop.serial));
                    if (g.tag == .call and (g.p.call.mode == .ct or g.p.call.mode == .interp) and g.step >= 4) break;
                }
                return self.failN(f.node, "@thisloop() isn't in a loop", .{});
            },
            .@"defer" => {
                if (args.len != 1) return self.failN(f.node, "@defer takes what to run", .{});
                const blk = self.blockOf(i) orelse return self.failN(f.node, "@defer isn't in a block", .{});
                try blk.defers.append(self.a, .{ .node = args[0], .slot = f.argSlot(args, 0) });
                return self.finish(i, try self.voidVal());
            },
            .yield => {
                var k = i;
                while (k > 0) {
                    k -= 1;
                    const g = self.fr(k);
                    if (g.tag == .block and g.p.blk.in_defers) return self.finish(i, g.p.blk.yielded.?);
                }
                return self.failN(f.node, "@yield() is only in deferred code", .{});
            },
            .compiles, .typeof => {
                if (args.len != 1) return self.failN(f.node, "@{s} takes one expression", .{@tagName(b)});
                const st = try self.new(CompSt, .{
                    .mark = if (f.cx) |v| v.body().addresses.mark() else .{},
                    .ir_len = if (f.cx) |v| v.body().ir.items.len else 0,
                    .regs_len = if (f.cx) |v| v.body().regs.items.len else 0,
                    .loops = if (f.cx) |v| v.body().loops else 0,
                    .arg = args[0],
                    .typeof = b == .typeof,
                });
                self.become(i, .compiles, .{ .comp = st });
            },
            .outlineast => {
                if (args.len != 1 or args[0] != .call) return self.failN(f.node, "@outlineast takes a macro call", .{});
                const st = try self.new(MethodSt, .{ .name = "", .args = args[0].call[1..] });
                self.become(i, .method, .{ .method = st });
                self.fr(i).step = 10;
                return self.pushEval(args[0].call[0], self.fr(i).scope, self.fr(i).cx);
            },
            .fnptr => {
                if (args.len != 2 or args[0] != .call or !isId(args[0].call[0], "[]"))
                    return self.failN(f.node, "@fnptr takes [argument types] and a result type", .{});
                const flat = try self.a.alloc(Ast, args[0].call.len);
                @memcpy(flat[0 .. flat.len - 1], args[0].call[1..]);
                flat[flat.len - 1] = args[1];
                self.become(i, .bargs, .{ .bargs = .{ .b = b, .args = flat } });
            },
            .@"extern" => {
                if (args.len != 4 or args[2] != .call or !isId(args[2].call[0], "[]"))
                    return self.failN(f.node, "@extern takes a name, a function, [argument types] and a result type", .{});
                const items = args[2].call[1..];
                const flat = try self.a.alloc(Ast, items.len + 3);
                flat[0] = args[0];
                flat[1] = args[1];
                @memcpy(flat[2 .. flat.len - 1], items);
                flat[flat.len - 1] = args[3];
                self.become(i, .bargs, .{ .bargs = .{ .b = b, .args = flat } });
            },
            else => {
                const syntax: u32 = switch (b) {
                    .gensym, .unbind, .bind => 1,
                    .@".", .@":", .offsetof => 2,
                    else => 0,
                };
                self.become(i, .bargs, .{ .bargs = .{ .b = b, .args = args, .syntax = syntax } });
                return self.stBargs(i);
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
        const st = &f.p.bargs;
        while (st.k < st.args.len) {
            const k = st.k;
            st.k += 1;
            if (k < 32 and st.syntax & (@as(u32, 1) << @intCast(k)) != 0) {
                try self.vals.append(self.a, try self.astVal(st.args[k]));
                continue;
            }
            if (f.cx == null and self.seen == null and st.args[k] != .call) {
                try self.vals.append(self.a, try self.atom(st.args[k], f.scope, i + 1, f.argSlot(st.args, k)));
                continue;
            }
            return self.pushSlot(st.args[k], f.scope, f.cx, f.argSlot(st.args, k));
        }
        // Builtins consume the arguments before replacing the frame or
        // pushing more values. The stack already holds a contiguous slice.
        const args = self.vals.items[f.base..];
        // A write performed by the lowerer would run once, even inside a
        // repeated loop. Leave such bodies and named repeats to the evaluator.
        if (self.building_ir) switch (st.b) {
            .@"=" => if (args.len != 2 or args[0].loc != .reg) return error.CompileError,
            .repeat => if (args.len != 0) return error.CompileError,
            .where => if (args.len != 1 or args[0].loc != .reg) return error.CompileError,
            // A bare @bind inside a branch may only exist on one path.
            .bind => if (i == 0 or self.fr(i - 1).tag != .block) return error.CompileError,
            else => {},
        };
        if (self.probe) |p| p.operands(self, f.scope, st.b, args);
        return builtins.apply(self, i, st.b, args);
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
        const tree = parse.parse(self, file, &d) catch |e| switch (e) {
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
            .id => |r| r.gets(),
            .nil => "",
            .call, .val => blk: {
                // A standalone string yields its bytes, just like a source literal.
                if (x == .val) {
                    const t = deref(x.val.ty);
                    if (self.isArrT(t)) {
                        const a = self.entry(t).?.arr;
                        if ((a.elem.raw == .uchar or a.elem.raw == .schar) and !self.isPtr(a.elem))
                            break :blk x.val.data[0..a.len];
                    }
                }
                var w: std.Io.Writer.Allocating = .init(self.a);
                x.fmt(self).format(&w.writer) catch return error.OutOfMemory;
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
                if (st.defers.items.len == 0) {
                    if (st.tail) |tail| {
                        if (st.i == tail.start and st.functions == self.functions.items.len and tail.matches(f.scope)) {
                            self.serial += tail.serials;
                            return self.finish(i, try self.voidVal());
                        }
                    }
                    if (st.probe) |p| {
                        if (st.i == st.items.len) {
                            if (p.finish(self)) |tail|
                                self.constructors.getPtr(f.scope.this.?).?.tail = try self.new(ctor_plan.Tail, tail);
                        } else if (self.probe == null) p.begin(self, st.i);
                    }
                }
                if (st.i < st.items.len) {
                    self.vals.items.len = f.base;
                    const k = st.i;
                    st.i += 1;
                    return self.pushSlot(st.items[k], f.scope, f.cx, f.argSlot(st.items, k));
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
                    const deferred = st.defers.items[st.di];
                    return self.pushSlot(deferred.node, f.scope, f.cx, deferred.slot);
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
                return self.pushSlot(st.args[0], f.scope, f.cx, f.argSlot(st.args, 0));
            },
            1 => {
                const c = self.pop();
                // decided while compiling when it's compile-time code or a
                // compile-time condition; a runtime bool is a runtime if,
                // both branches code, whatever it happens to be
                if (f.cx == null or self.isCt(c.T)) {
                    const k = try self.boolOf(f.cx, c, at);
                    if (!k and st.args.len == 2) return self.finish(i, try self.voidVal());
                    const index: usize = if (k) 1 else 2;
                    const selected = st.args[index];
                    f.slot = f.argSlot(st.args, index);
                    f.tag = .eval;
                    f.node = selected;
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
                return self.pushSlot(body, f.scope, f.cx, f.childSlot(1));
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

    fn declareStructure(self: *State, i: usize, func: *Function) Error!void {
        if (func.params.len > 255) return self.fail(func.loc.get(), "too many constructor parameters", .{});
        const idx = try self.types.add(self.a, .{ .@"struct" = .{} });
        const t = self.mk(idx);
        const ver = try self.newVersion(func, &.{}, t);
        ver.given = t;
        func.constructor = .{
            .params = try self.a.alloc(Type, func.params.len),
            .version = ver,
        };
        try call.startCall(self, i, func, &.{}, false);
        const st = self.fr(i).p.call;
        st.declaring = true;
        st.ver = ver;
        st.R = t;
        st.callee.ret = t;
        if (func.loc.get()) |loc| try self.struct_at.put(self.a, idx, loc);
    }

    pub fn startFunctionBody(self: *State, i: usize, params: *Scope, cx: ?*Version) Error!void {
        const f = self.fr(i);
        const st = f.p.call;
        f.step = 4;
        st.vscope = params;
        if (st.func.constructor == null) {
            const func = st.func;
            if (st.prepared) |program| return program.start(self, st);
            if (cx != null or self.building_ir)
                return self.pushEval(func.body, params, cx);
            // The first call has already checked the signature. Only cache an
            // implementation if every instruction could be lowered.
            if (func.resolved == null and func.branch_code == null and st.ccx == null and self.probe == null and self.seen == null and
                (st.mode == .inl or st.mode == .interp or (st.mode == .ct and st.key.len == 0)) and func.body == .call)
            {
                if (branch.prepare(self, st)) |program| {
                    func.branch_code = try self.new(branch.Program, program);
                    return program.start(self, st);
                } else |err| switch (err) {
                    error.Dynamic => {},
                    else => |e| return e,
                }
            }
            if (func.resolved == null) func.resolved = try self.new(Ast, func.body);
            return self.pushSlot(func.body, params, cx, func.resolved);
        }
        // Keep the outermost block alive for the implicit return. Parameters
        // are in its parent and never become members.
        const sc = try self.child(params, .block);
        sc.this = st.R.raw;
        sc.own = self.ownFrom(cx);
        st.vscope = sc;
        if (st.declaring) {
            try self.constructors.put(self.a, st.R.raw, .{ .namespace = sc, .function = st.func });
        }
        try self.pushEval(st.func.body, sc, cx);
        try self.startBlock(i + 1, st.func.body.call[1..], false);
        if (!st.declaring and self.seen == null) {
            const ctor = self.constructors.getPtr(st.R.raw).?;
            const block = self.fr(i + 1).p.blk;
            block.tail = ctor.tail;
            block.functions = self.functions.items.len;
            if (!ctor.examined) {
                ctor.examined = true;
                for (ctor.namespace.entries.items) |binding| {
                    const v = binding.val orelse continue;
                    if (!self.plainIs(v.T, .Fn)) continue;
                    block.probe = try self.new(ctor_plan.Probe, .{ .scope = sc, .functions = block.functions });
                    break;
                }
            }
        }
    }

    pub fn constructorResult(self: *State, st: *CallSt) Error!?Val {
        const sc = st.vscope.?;
        const at = st.func.loc.get();
        if (!st.declaring) return try self.interpretedInstance(st.R, sc, at);
        const roots = try self.setMembers(st.R.raw, sc, at);
        self.constructors.getPtr(st.R.raw).?.ready = true;
        if (self.isCt(st.R)) return null;
        return try self.buildInstance(st.ver.?, roots, at);
    }

    // The declaration fixed the layout. Copy each backing allocation once,
    // even when its first visible binding is an interior view.
    fn interpretedInstance(self: *State, t: Type, scope: *Scope, at: ?SrcRef) Error!Val {
        const result = try self.newMem(t);
        const st = self.types.get(t.raw).@"struct";
        for (st.storage, self.constructors.get(t.raw).?.sources) |storage, index| {
            const m = st.members[index];
            const v = (scope.ownVal(try self.symOf(m.name)) orelse null) orelse
                return self.fail(at, "missing field `{s}` during construction", .{m.name});
            const place = try self.storagePlace(v, m.name, at);
            if (place.memory == null or !teq(storage.type, place.backingType(self)) or
                storage.offset + place.offset != m.offset.?)
                return self.fail(at, "construction changed the storage of `{s}`", .{m.name});
            const src: [*]const u8 = @ptrFromInt(place.memory.?);
            const n = try self.size(storage.type);
            @memcpy(result.loc.mem[storage.offset..][0..n], src[0..n]);
        }
        return result;
    }

    /// A location in construction storage. Names and view types do not
    /// participate in identity: a cast or a subobject keeps the same root.
    const StoragePlace = struct {
        memory: ?usize = null,
        version: ?*Version = null,
        allocation: u32 = 0,
        offset: usize = 0,

        fn same(a: StoragePlace, b: StoragePlace) bool {
            return a.memory == b.memory and a.version == b.version and a.allocation == b.allocation;
        }

        fn backingType(p: StoragePlace, self: *State) Type {
            if (p.memory) |addr| return self.allocOf(addr).?.type;
            return p.version.?.regs.items[p.backing()];
        }

        fn backing(p: StoragePlace) Reg {
            return p.version.?.addresses.backing(p.allocation);
        }
    };

    fn storagePlace(self: *State, v: Val, name: []const u8, at: ?SrcRef) Error!StoragePlace {
        const place: StoragePlace = switch (v.loc) {
            .mem => |m| blk: {
                const addr = @intFromPtr(m);
                const allocation = self.allocOf(addr) orelse return self.fail(at, "a struct member has no storage", .{});
                break :blk .{ .memory = allocation.base, .offset = addr - allocation.base };
            },
            .reg => |r| blk: {
                const body = r.ver.body();
                const addr = if (r.ind) body.addresses.get(r.r) else try body.addresses.addressOf(self.a, r.r);
                if (addr.origin == .dynamic) return self.fail(at, "`{s}` is at an offset only known at runtime, and a struct's members are where its block put them: keep the offset in a field and index with it in a function", .{name});
                if (addr.origin != .local) return self.fail(at, "a struct member's backing storage must be known during construction", .{});
                const off = std.math.cast(usize, addr.offset) orelse return self.fail(at, "a struct member points before its storage", .{});
                break :blk .{ .version = body, .allocation = addr.id, .offset = off };
            },
        };
        const span = if (place.memory) |addr| self.allocOf(addr).?.len else try self.size(place.version.?.regs.items[place.backing()]);
        if (place.offset > span or (try self.size(deref(v.T))) > span - place.offset)
            return self.fail(at, "a struct member extends beyond its backing storage", .{});
        return place;
    }

    /// Allocate each backing region once; member references select views
    /// into it. This works for aliases, differently typed views and subobjects.
    fn layoutStorage(self: *State, idx: TypeIdx, members: []TypeMap.StructMember, places: []const ?StoragePlace) Error![]const StoragePlace {
        var storage: List(TypeMap.Storage) = .empty;
        var roots: List(StoragePlace) = .empty;
        var sources: List(usize) = .empty;
        var end: usize = 0;
        for (members, places, 0..) |member_view, loc_view, i| {
            const p = loc_view orelse continue;
            // Assigning a region sets the offsets of all its aliases.
            if (member_view.offset != null) continue;
            try roots.append(self.a, p);
            try sources.append(self.a, i);
            const backing = p.backingType(self);
            const region = try self.layout(backing);
            var alignment: usize = region.alignment;
            for (members, places) |m, loc| if (loc) |q| {
                if (!p.same(q)) continue;
                const l = try self.layout(m.type);
                if (q.offset > region.size or l.size > region.size - q.offset)
                    return self.fail(null, "struct member `{s}` extends beyond its backing storage", .{m.name});
                alignment = @max(alignment, l.alignment);
            };
            const base = std.mem.alignForward(usize, end, alignment);
            try storage.append(self.a, .{ .offset = base, .type = backing });
            for (members, places) |*m, loc| if (loc) |q| {
                if (p.same(q)) m.offset = base + q.offset;
            };
            end = base + region.size;
        }
        try self.types.set(self.a, idx, .{ .@"struct" = .{ .members = members, .storage = storage.items } });
        self.constructors.getPtr(idx).?.sources = sources.items;
        return roots.items;
    }

    fn ownFrom(self: *State, cx: ?*Version) @FieldType(Scope, "own") {
        const body = if (cx) |v| v.body() else null;
        return .{ .alloc = self.alloc_seq, .body = body, .regs = if (body) |b| b.regs.items.len else 0 };
    }
    /// whether p is storage the struct's block made
    fn ownStorage(self: *State, scope: *Scope, p: StoragePlace) bool {
        const own = scope.own orelse return true;
        if (p.memory) |addr| return self.allocOf(addr).?.seq >= own.alloc;
        return p.version == own.body and p.backing() >= own.regs;
    }

    /// the struct's members: what its block bound. a reference to storage
    /// the block made is a field, a view of it; a reference to storage from
    /// outside stays one, and belongs to the type.
    fn setMembers(self: *State, idx: TypeIdx, scope: *Scope, at: ?SrcRef) Error![]const StoragePlace {
        var ms: List(TypeMap.StructMember) = .empty;
        var places: List(?StoragePlace) = .empty;
        for (scope.entries.items) |e| {
            const v = e.val orelse continue;
            const t = deref(v.T);
            const place = if (v.T.decorators.@"&") try self.storagePlace(v, e.name, at) else null;
            if (place) |p| if (!self.ownStorage(scope, p)) {
                if (p.memory == null) return self.fail(at, "`{s}` refers to runtime storage from outside the struct's block: let makes a field of its own", .{e.name});
                try places.append(self.a, null);
                try ms.append(self.a, .{ .type = v.T, .name = e.name });
                continue;
            };
            const field = place != null;
            try places.append(self.a, place);
            if (!try self.reachesCt(t, 0) and try self.size(t) != 0) {
                if (!field) return self.fail(at, "`{s}` is a runtime value: only a field can be made at runtime", .{e.name});
                try self.checkRuntime(t, at);
            }
            if (field and t.raw == .any and !self.isPtr(t)) return self.fail(at, "a field can't be @any()", .{});
            if (field and !self.isPtr(t)) if (self.constructors.get(t.raw)) |ctor| {
                if (!ctor.ready) return self.fail(at, "that struct is still being defined", .{});
            };
            try ms.append(self.a, .{ .type = t, .name = e.name });
        }
        return self.layoutStorage(idx, ms.items, places.items);
    }

    /// Return each surviving allocation once, even for overlapping views.
    fn buildInstance(self: *State, ver: *Version, roots: []const StoragePlace, at: ?SrcRef) Error!Val {
        const t = ver.ret;
        const slots = self.types.get(t.raw).@"struct".storage;
        var runtime_bytes: usize = 0;
        for (slots, roots) |storage, place| {
            if (place.memory == null) runtime_bytes += try self.size(storage.type);
        }
        // Dense runtime results need no constant template or initial copy.
        const r = if (runtime_bytes == try self.size(t))
            regVal(ver, try self.newReg(ver, t), t, false)
        else blk: {
            const k = try self.newMem(t);
            for (slots, roots) |storage, place| {
                const addr = place.memory orelse continue;
                const n = try self.size(storage.type);
                const src: [*]const u8 = @ptrFromInt(addr);
                @memcpy(k.loc.mem[storage.offset..][0..n], src[0..n]);
            }
            if (runtime_bytes == 0) return k;
            break :blk try ops.copy(self, ver, regVal(ver, try self.materialize(ver, k, at), t, false), at);
        };
        for (slots, roots) |storage, place| {
            if (place.memory != null) continue;
            const dst = try self.subVal(ver, r, storage.offset, storage.type, at);
            const address = try self.addrOf(ver, dst, at);
            try self.emit(ver, .{ .mov = .{ .kind = cir.MOV_VP, .l = place.backing(), .r = address, .size = try self.size(storage.type) } });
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
                // A failed @compiles probe must leave the executable body alone.
                const slot = if (f.p.comp.typeof) f.childSlot(1) else null;
                return self.pushSlot(f.p.comp.arg, try self.child(f.scope, .block), f.cx, slot);
            },
            else => {
                const st = f.p.comp;
                const v = self.pop();
                if (f.cx) |ver| {
                    ver.body().ir.items.len = st.ir_len;
                    ver.body().regs.items.len = st.regs_len;
                    ver.body().addresses.restore(st.mark, st.regs_len);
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
        try self.bindId(f.scope, id.id, recv, srcOf(f.node));
        // only for the call: in a struct's block it would be a member
        f.unbind = .{ .scope = f.scope, .sym = try self.symOfRef(id.id), .name = id.id.gets() };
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
            return call.startSyntaxCall(self, i, self.functions.items[rd(u32, recv).*], st.args, true);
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
            return self.pushSlot(st.args[k], f.scope, f.cx, f.argSlot(st.args, k));
        }
        return self.callFnptr(i, st.fp, self.vals.items[f.base..], at);
    }

    pub fn callAddress(ver: *Version, target: ?*Version, args: []const Reg, d: Reg) void {
        const known = if (target) |t| t.done and !t.coroutine else false;
        ver.body().addresses.call(if (known) &target.?.body().addresses else null, args, d);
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
        const ptr = try self.materialize(f.cx, fp, at);
        const callee = ver.body().addresses.get(ptr);
        const target = if (callee.origin == .function) self.versions.items[callee.id] else null;
        callAddress(ver, target, args.items, d);
        try self.emit(ver, .{ .call = .{ .@"fn" = ptr, .d = d, .args = args.items.ptr } });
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

test "reuse syntax with fresh caller values and preserve editor observations" {
    const path = "macro.cshl";
    const source =
        \\@bind[id, @fn[[x as @ast()], @inlineast(), x]];
        \\@bind[run, @fn[[a as @int()], @volatile(@int()), id(a)]];
        \\@if[run(1) != 1, @compileerror("first value")];
        \\@if[run(2) != 2, @compileerror("stale value")];
    ;
    for ([_]bool{ false, true }) |record| {
        var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
        defer arena.deinit();
        const s = try State.create(arena.allocator(), std.testing.io);
        try s.sources.put(s.a, path, source);
        var prof: Prof = .{};
        s.prof = &prof;
        var seen: Seen = .{ .path = path };
        if (record) s.seen = &seen;
        try s.runRoot(path);
        try std.testing.expectEqual(@as(u64, if (record) 2 else 1), prof.modes[0]);
        try std.testing.expectEqual(0, prof.macro_hits);
        if (!record) try std.testing.expect(State.isId(s.functions.items[1].resolved.?.*, "a"));
        if (record) {
            const pos: u64 = std.mem.indexOf(u8, source, "x]];").?;
            const body = seen.recs.get((pos << 32) | (pos + 1)).?;
            try std.testing.expectEqual(2, body.n);
        }
    }
}

test "interpreted constructors keep initializers and omit trailing method definitions" {
    const path = "constructor.cshl";
    const source =
        \\@bind[S, @structure[[n as @refT(@sint())], {
        \\    n = n + 1;
        \\    @bind[x, @at(@where(n as @sint()))];
        \\    @bind[method, @fn[[a as @sint()], @sint(), a + 1]];
        \\}]];
        \\@bind[count, @at(@where(0 as @sint()))];
        \\@bind[a, S(count)];
        \\@bind[b, S(count)];
        \\@if[a.x != 1, @compileerror("lost first instance")];
        \\@if[b.x != 2, @compileerror("lost initializer")];
        \\@if[S.method(count) != 3, @compileerror("lost method")];
    ;
    for ([_]bool{ false, true }) |record| {
        var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
        defer arena.deinit();
        const s = try State.create(arena.allocator(), std.testing.io);
        try s.sources.put(s.a, path, source);
        var seen: Seen = .{ .path = path };
        if (record) s.seen = &seen;
        const before = s.functions.items.len;
        try s.runRoot(path);
        // The constructor, its method, and the first interpreted method.
        try std.testing.expectEqual(before + 3 + @as(usize, @intFromBool(record)), s.functions.items.len);
    }
}

test "constructor method suffix respects macro dependencies and local captures" {
    const path = "dependencies.cshl";
    const source =
        \\@bind[flag, @at(@where(0 == 1))];
        \\@bind[observed, @at(@where(0))];
        \\@bind[make, @fn[[], @inlineast(), @if[flag,
        \\    '{ observed = observed + 1; @fn[[], @int(), 2] },
        \\    '@fn[[], @int(), 1]]]];
        \\@bind[Dynamic, @structure[[], { @bind[m, make()]; }]];
        \\Dynamic();
        \\flag = 1 == 1;
        \\Dynamic();
        \\@if[observed != 1, @compileerror("skipped a macro side effect")];
        \\@bind[Capture, @structure[[n as @sint()], {
        \\    @bind[local, @fn[[], @inlineast(), 'n]];
        \\    @bind[value, @at(@where(local()))];
        \\    @bind[method, @fn[[], @sint(), 0]];
        \\}]];
        \\@if[Capture(1).value != 1, @compileerror("bad first capture")];
        \\@if[Capture(2).value != 2, @compileerror("stale capture")];
        \\@bind[choose, @fn[[], @inlineast(), @if[1 == 1,
        \\    '@fn[[], @int(), 0],
        \\    '{ observed = observed + 1; @fn[[], @int(), 1] }]]];
        \\@bind[Rebound, @structure[[], { @bind[m, choose()]; }]];
        \\Rebound();
        \\@if[observed != 1, @compileerror("unexpected side effect")];
        \\`'@bind[`@id("=="), @fn[[a as @int(), b as @int()], @comptime(@bool()), 0 != 0]];
        \\Rebound();
        \\@if[observed != 1, @compileerror("resolved macro changed its operator")];
    ;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    try s.sources.put(s.a, path, source);
    try s.runRoot(path);
}

test "a closure resolves the assignment, addition and both uses of its variable" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    const path = "capture.cshl";
    try s.sources.put(s.a, path,
        \\@bind[x, @at(@where(0))];
        \\@bind[y, @fn[[], @any(), x = x + 1]];
        \\y(); y();
        \\@if[x != 2, @compileerror("wrong count")];
    );
    try s.runRoot(path);
    const func = s.functions.items[0];
    const body = func.resolved.?.call;
    try std.testing.expect(body.ptr != func.body.call.ptr);
    const add = body[2].call;
    try std.testing.expectEqual(B.@"=", State.rd(B, body[0].val.value()).*);
    try std.testing.expectEqual(B.@"+", State.rd(B, add[0].val.value()).*);
    try std.testing.expect(body[1].val.ty.decorators.@"&");
    try std.testing.expectEqual(body[1].val.data, add[1].val.data);
    try std.testing.expectEqual(@as(i128, 2), State.smallIntVal(body[1].val.value()).?);
    try std.testing.expect(func.body.call[1] == .id);
    try std.testing.expectEqual(State.srcOf(func.body.call[1]), State.srcOf(body[1]));
}

test "invariant guards leave invalid syntax untouched" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const s = try State.create(arena.allocator(), std.testing.io);
    s.engine.mode = .ast;
    const path = "lazy.cshl";
    try s.sources.put(s.a, path,
        \\@bind[n, 5];
        \\@bind[id, @fn[[arg as @int()], @any(), arg]];
        \\@bind[flag, 1 != 0];
        \\@bind[select, @fn[[], @any(), @if[flag, id(n), unknown(n)]]];
        \\select();
    );
    try s.runRoot(path);
    const identity = s.functions.items[0];
    const select = s.functions.items[1];
    const body = select.resolved.?.call;
    try std.testing.expect(identity.resolved.?.* == .id);
    try std.testing.expect(body[1] == .val);
    try std.testing.expect(body[2].call[0] == .val);
    try std.testing.expect(body[2].call[1] == .val);
    try std.testing.expect(select.body.call[2].call[1] == .id);
    try std.testing.expect(body[3].call.ptr == select.body.call[3].call.ptr);
}
