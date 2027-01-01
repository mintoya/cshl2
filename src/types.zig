const std = @import("std");
pub const TypeIdx = enum(u32) {
    const Self = @This();

    void,
    bool,
    type,
    ast,
    inlineast,
    any,

    int,
    // c integer
    schar,
    sshort,
    sint,
    slong,
    slonglong,
    uchar,
    ushort,
    uint,
    ulong,
    ulonglong,
    // c floating point: float, double
    float,
    lfloat,
    //
    builtin,
    Fn,
    _,
    pub const cintTypes = enum(u8) {
        schar,
        sshort,
        sint,
        slong,
        slonglong,
        uchar,
        ushort,
        uint,
        ulong,
        ulonglong,
    };
    pub const comptimeTypes = enum(u8) {
        builtin,
        type,
        ast,
        inlineast,
        any,
        int,
        Fn,
    };
    pub fn get_cint(this: Self) ?cintTypes {
        const fields = @typeInfo(cintTypes).@"enum".field_names;
        inline for (fields) |fieldname|
            if (this == @field(Self, fieldname))
                return @field(cintTypes, fieldname);
        return null;
    }
    pub fn get_comptime(this: Self) ?comptimeTypes {
        const fields = @typeInfo(comptimeTypes).@"enum".field_names;
        inline for (fields) |fieldname|
            if (this == @field(Self, fieldname))
                return @field(comptimeTypes, fieldname);
        return null;
    }
};
pub const BuiltinTypes = enum(u8) {
    // all functions,  so @name(...)
    void, // () void type
    bool, // () bool type
    type, // () type type
    ast, // () ast type
    inlineast, // () inline ast type, when returned from a function, get's unquoted, otherwise meaningless
    outlineast, // (function call) given functoin that returns inlineast, gives the ast before it get's unquoted
    any, // () type of any, only meaningful in functoin signature and type casting
    int, // () compiel time integer, arbitrary precision, signed
    schar, // () signed c char
    sshort, // () signecd c short
    sint, // () signed c int
    slong, // () signed c long
    slonglong, // () signed c longlong
    uchar, // () unsigned c longlong
    ushort, // () unsigned c longlong
    uint, // () unsigned c longlong
    ulong, // () unsigned c longlong
    ulonglong, // () unsigned c longlong
    float, // () c float
    lfloat, // () c double
    arr, // (N,T) type of an array of N T's
    ptr, // (T) pointer to T
    refT, // (T) referance to T
    @"var", // (T) a function's last parameter: the rest of the arguments, each taken as a T parameter would, as one [] ast; T is an ast form
    fnptr, // ((..A),R) type of  function pointer that takes args ..A and returns R
    @"comptime", // (T) compile time version of type T
    @"const", // (T) constant version of type T
    @"volatile", // (T) volatile verison of type T
    restrict, // (T) restrict verison of type T
    unqualified, // (T) T with no reference, comptime, const or volatile on it: what `as` to it strips
    this, // () within a struct, refers to the  type being created
    Fn, // () type of all functions, signature cannot be determined until it's called
    opaqueType, // (str) type of a c type with the name str; its size, alignment and members are what the @cincludes say, if they say
    @"fn", // ([..params],R,body) a function; params are `name as T`. if R is comptime it's cached and doesnt run if the args match, if R is volatile , it always runs, useful for things like compile time maps of type to something else
    returntype, //()  type of currrent function's result, not allowed  for a function that retuns any (as that is circular dependancy)
    @"if", //
    loop, // (B) create loop context, runs B until it doesn't @repeat; gives B's last value
    thisloop, // () the enclosing loop's nestedness, for @repeat
    repeat, // (?) repeat loop, if calleed  with id, then use nestedness to determine which loop to repeat
    @"defer",
    unfold, // (...) takes a list of expressions and executes them
    yield,
    where, // (V) take address of V
    at, // (V) make a pointer to a referance to ti's pointee
    alloc, // (T) compile time storage for a T, zeroed; gives a pointer
    free, // (P) frees what @alloc gave
    zero,
    len,
    get,
    ast_stringeq, // (ast, str) whether the ast's text is str
    ast_string, // (ast) the ast's text: an atom's own, a call as (f a b)
    apply,
    gensym, // (id) generates ast that is an identifer based on id and something else
    id, // (str) generatie ast identifer of the string
    compileerror, // (str) generate compiel error who's content is str
    compiles, // (B) check if what's passed in
    log,
    typeof, // exact expression type, including qualifiers; use unqualified to strip them
    sizeof, // (T) size of type T in bytes
    alignof, // (T) alignment of type T in bytes
    offsetof,
    membertype,
    fieldname,
    fieldval,
    fieldtype,
    //
    isptr,
    isarray, // (T) whether it is an @arr[N, T] (not a pointer to one)
    isstruct, // (T) whether it is a structure (not a pointer to one)
    isfnptr, // (T) whether it is a @fnptr (not a pointer to one)
    isreferance,
    isconst,
    isvolatile,
    isrestrict,
    iscomptime,
    wherefrom, // (T) function that emitted this struct type, only works for cached versions
    whereargs, // (T) what @wherefrom(T) was given to make T: per argument a pointer to its type and a pointer to its value, @arr[n, @arr[2, @ptr(void)]]
    //
    import,
    using,
    bind,
    unbind,
    path,
    cinclude,
    structure, // [params, block] type with a fixed, eagerly lowered constructor
    coroutine, // [params, result, body] a function that constructs a suspended invocation
    @"suspend", // (value) return from a coroutine and resume after this instruction
    running, // (instance) true until the coroutine exits
    @"resume", // (instance) continue until the next suspension or return
    regname, // (V) the name of the register holding V in the C output, as a compile-time string, for @c's text; V is runtime: a reference is the register it's reached through. only means something in the function version it was taken in
    @"extern", // [name, F, [args..], R] F as a C function named name, external: its version for those argument types (runtime C types), giving R, with everything it calls lowered. top level only. what kind of function it is (noreturn, a calling convention) is a declaration of name before it, in the @cincludes
    c, // (T, ..parts) C giving a T (@void() for a statement): its parts are compile-time strings, C text, put together in order; a value goes in as @regname(V). no name in the text is the language's. runtime only, but for T a type: then the text is a C type (struct stat, size_t, int (*)[4], __typeof__(qsort)), with the @cincludes so far, and a struct or union is @opaqueType of its C name; and for T a compile-time C int: then the text is C's integer constant expression (a macro, sizeof, arithmetic), its value
    @"+",
    @"-",
    @"*",
    @"/",
    @"%",
    @"==",
    @"!=",
    @"<",
    @">",
    @"<=",
    @">=",
    @"<=>",
    @"and",
    @"or",
    xor,
    band,
    bor,
    bxor,
    shl,
    shr,
    as,
    @"=",
    @".",
    @":",
    @"{}",
};
const List = std.ArrayList;
const SGList = @import("sglist.zig").SgList;
pub const Decor = packed struct {
    @"comptime": bool = false,
    @"const": bool = false,
    @"volatile": bool = false,
    // @"atomic": bool, // c11
    @"*": enum(u2) {
        restrict = 2,
        default = 1,
        value = 0,
    } = .value,
    pub fn len(self: *const @This()) usize {
        var result: usize = 0;
        while (@as([*]const Decor, @ptrCast(self))[result].@"*" != .value)
            result = result + 1;
        return result + 1;
    }
    pub fn toSlice(self: *const @This()) []const Decor {
        const levels: [*]const Decor = @ptrCast(self);
        return levels[0..self.len()];
    }
};
test "Decor len and toSlice" {
    const d = [_]Decor{
        .{ .@"const" = true, .@"*" = .default },
        .{ .@"volatile" = true, .@"*" = .default },
        .{},
    };
    try std.testing.expectEqual(@as(usize, 3), d[0].len());
    try std.testing.expectEqual(@as(usize, 1), d[2].len());
    try std.testing.expectEqual(@as(usize, 3), d[0].toSlice().len);
    try std.testing.expect(d[1].toSlice()[0].@"volatile");
}
const DecorMap = struct {
    const Bits = @typeInfo(Decor).@"struct".backing_integer.?;
    // Single-level qualifiers fit in a few bits. Keep their indices here
    // so repeated @comptime and @volatile types need no slice hashing.
    single: [1 << @bitSizeOf(Decor)]DecorIdx = @splat(0),
    map: std.ArrayHashMapUnmanaged(
        []const Decor,
        DecorIdx,
        struct {
            pub fn hash(self: @This(), K: []const Decor) u32 {
                _ = self;
                // the bits of each entry: its bytes can have padding
                var h = std.hash.Wyhash.init(0);
                for (K) |d| h.update(&.{@as(u8, @as(Bits, @bitCast(d)))});
                return @truncate(h.final());
            }
            pub fn eql(self: @This(), a: []const Decor, b: []const Decor, b_index: usize) bool {
                _ = self;
                _ = b_index;
                return std.mem.eql(Decor, a, b);
            }
        },
        true,
    ) = .empty,
    list: SGList(Decor, 5, 11) = .empty,
    pub const empty: @This() = .{};
    pub fn getOrSet(
        self: *@This(),
        alloc: std.mem.Allocator,
        key: []const Decor,
    ) !DecorIdx {
        std.debug.assert(key.len != 0 and key[0].len() == key.len);
        // Zero always denotes the plain level, including in an empty TypeMap.
        const single = if (key.len == 1)
            &self.single[@as(Bits, @bitCast(key[0]))]
        else
            null;
        if (single) |slot| {
            if (key[0] == Decor{} or slot.* != 0) return slot.*;
        } else if (self.map.get(key)) |v| return v;
        const new = try self.list.getContiguous(alloc, key.len);
        const res: DecorIdx = @intCast(self.list.len - new.len + 1);
        @memcpy(new, key);
        if (single) |slot| slot.* = res else try self.map.put(alloc, new, res);
        return res;
    }
    pub fn asSlice(
        self: *const @This(),
        val: DecorIdx,
    ) []const Decor {
        if (val == 0) return &.{.{}};
        const first: *const Decor = @ptrCast(self.list.getConst(val - 1));
        return first.toSlice();
    }
};
test "decor map" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var m = DecorMap.empty;

    const plain = try m.getOrSet(a, &.{.{}});
    try std.testing.expectEqual(plain, try m.getOrSet(a, &.{.{}}));
    const ct = try m.getOrSet(a, &.{.{ .@"comptime" = true }});
    try std.testing.expect(ct != plain);
    // T * const volatile: a const volatile pointer to a T
    const cv_pointer = try m.getOrSet(a, &.{ .{ .@"const" = true, .@"volatile" = true, .@"*" = .default }, .{} });
    try std.testing.expectEqual(cv_pointer, try m.getOrSet(a, &.{ .{ .@"volatile" = true, .@"const" = true, .@"*" = .default }, .{} }));
    try std.testing.expectEqualSlices(Decor, &.{.{}}, m.asSlice(plain));
    const vol = try m.getOrSet(a, &.{.{ .@"volatile" = true }});
    try std.testing.expect(vol != ct and vol != cv_pointer);
    try std.testing.expectEqual(ct, try m.getOrSet(a, &.{.{ .@"comptime" = true }}));
    try std.testing.expectEqualSlices(Decor, &.{.{ .@"volatile" = true }}, m.asSlice(vol));
    try std.testing.expectEqualSlices(Decor, &.{ .{ .@"const" = true, .@"volatile" = true, .@"*" = .default }, .{} }, m.asSlice(cv_pointer));
    // const T *: a pointer to const, not a const pointer
    try std.testing.expect(cv_pointer != try m.getOrSet(a, &.{ .{ .@"*" = .default }, .{ .@"const" = true } }));

    var buf = [_]Decor{ .{ .@"const" = true, .@"*" = .default }, .{} };
    const const_pointer = try m.getOrSet(a, &buf);
    buf = .{ .{ .@"*" = .default }, .{} };
    try std.testing.expectEqual(const_pointer, try m.getOrSet(a, &.{ .{ .@"const" = true, .@"*" = .default }, .{} }));
    try std.testing.expect(const_pointer != try m.getOrSet(a, &buf));
    // a restrict pointer isn't a plain one
    try std.testing.expect(const_pointer != try m.getOrSet(a, &.{ .{ .@"const" = true, .@"*" = .restrict }, .{} }));
    try std.testing.expectEqual(@as(usize, 2), m.asSlice(try m.getOrSet(a, &.{ .{ .@"*" = .restrict }, .{} })).len);
}

pub const Layout = struct {
    size: usize,
    alignment: u16,
    pub fn of(t: type) @This() {
        return .{ .size = @sizeOf(t), .alignment = @alignOf(t) };
    }
};
pub const CtInt = extern struct {
    data: extern union {
        limb: u64,
        big: *const std.math.big.int.Const,
    },
    meta: u8,
    pub const is_big: u8 = 1;
    pub const is_neg: u8 = 2;
};
const DecorIdx = u30;
pub const Type = struct {
    raw: TypeIdx,
    decorators: packed struct {
        @"&": bool = false,
        /// a function's last parameter, taking the rest of the arguments
        rest: bool = false,
        decor: DecorIdx = 0,
    } = .{},

    pub const LayoutError = error{ NoLayout, Unimplemented };

    pub fn layout(self: Type, types: *const TypeMap) LayoutError!Layout {
        // a level after the pointee's: a pointer
        if (types.levels(self).len > 1) return .of(*anyopaque);
        return switch (self.raw) {
            .void => .{ .size = 0, .alignment = 1 },
            .bool => .of(bool),
            .schar => .of(i8),
            .uchar => .of(u8),
            .sint => .of(c_int),
            .uint => .of(c_uint),
            .slong => .of(c_long),
            .ulong => .of(c_ulong),
            .sshort => .of(c_short),
            .ushort => .of(c_ushort),
            .slonglong => .of(c_longlong),
            .ulonglong => .of(c_ulonglong),
            .float => .of(f32),
            .lfloat => .of(f64),
            .int => .of(CtInt),
            .builtin => .of(BuiltinTypes),
            .type => .of(Type),
            .inlineast, .ast => .of(@import("ast.zig").Ast),
            .Fn => .of(FunctionHandle),
            .any => return error.NoLayout,
            _ => switch (types.get(self.raw)) {
                .fnptr, .coroutine, .@"struct", .arr, .@"opaque" => try types.cachedLayout(self.raw),
            },
        };
    }
};

pub const FunctionHandle = u32;
/// Allocate from the compilation arena. Replacing an entry must leave its
/// previous slices valid for callers that retained member pointers.
pub const TypeMap = struct {
    const Self = @This();
    pub const StructMember = struct {
        type: Type,
        name: []const u8,
        /// Byte offset in the instance, or null for a namespace binding.
        offset: ?usize = null,
    };
    pub const Storage = struct {
        offset: usize,
        type: Type,
    };
    pub const Struct = struct {
        members: []const StructMember = &.{},
        storage: []const Storage = &.{},    };
    pub const Entry = union(enum) {
        @"struct": Struct,
        fnptr: []const Type,
        coroutine: struct { version: u32, layout: Layout },
        arr: struct { len: u64, elem: Type },
        /// a C type known only by its name
        @"opaque": []const u8,
    };

    const first: u32 = @backingInt(TypeIdx.Fn) + 1;
    decors: DecorMap = .empty,
    entries: List(struct { Entry, Type.LayoutError!Layout }) = .empty,
    pub const empty: Self = .{};
    pub inline fn levels(self: *const Self, t: Type) []const Decor {
        return self.decors.asSlice(t.decorators.decor);
    }
    pub fn withLevels(self: *Self, alloc: std.mem.Allocator, t: Type, lv: []const Decor) !Type {
        var result = t;
        result.decorators.decor = try self.decors.getOrSet(alloc, lv);
        return result;
    }

    pub fn add(self: *Self, alloc: std.mem.Allocator, entry: Entry) !TypeIdx {
        const idx: TypeIdx = @fromBackingInt(@intCast(first + @as(u32, @intCast(self.entries.items.len))));
        try self.entries.ensureUnusedCapacity(alloc, 1);
        self.entries.appendAssumeCapacity(.{ try owned(alloc, entry), entryLayout(entry, self) });
        return idx;
    }
    pub fn set(self: *Self, alloc: std.mem.Allocator, idx: TypeIdx, entry: Entry) !void {
        const i = @backingInt(idx) - first;
        const new = try owned(alloc, entry);
        self.entries.items[i] = .{ new, entryLayout(new, self) };
    }
    /// an opaque type's layout, as C has it
    pub fn setLayout(self: *Self, idx: TypeIdx, l: Layout) void {
        self.entries.items[@backingInt(idx) - first][1] = l;
    }
    /// the layout worked out again, now what it's made of may have one
    pub fn relayout(self: *Self, idx: TypeIdx) void {
        const e = &self.entries.items[@backingInt(idx) - first];
        e[1] = entryLayout(e[0], self);
    }
    fn owned(alloc: std.mem.Allocator, entry: Entry) !Entry {
        return switch (entry) {
            .@"struct" => |st| blk: {
                const members = try alloc.dupe(StructMember, st.members);
                break :blk .{ .@"struct" = .{ .members = members, .storage = try alloc.dupe(Storage, st.storage) } };
            },
            .fnptr => |members| .{ .fnptr = try alloc.dupe(Type, members) },
            .@"opaque" => |name| .{ .@"opaque" = try alloc.dupe(u8, name) },
            .arr, .coroutine => entry,
        };
    }
    fn entryLayout(entry: Entry, types: *const TypeMap) Type.LayoutError!Layout {
        return switch (entry) {
            .fnptr => .of(*fn () callconv(.c) void),
            .@"struct" => |st| structLayout(st, types),
            .coroutine => |c| c.layout,
            .@"opaque" => error.NoLayout,
            .arr => |a| blk: {
                const l = (try a.elem.layout(types));
                break :blk .{ .size = l.size * a.len, .alignment = l.alignment };
            },
        };
    }
    fn structLayout(st: Struct, types: *const TypeMap) Type.LayoutError!Layout {
        var size: usize = 0;
        var alignment: u16 = 1;
        for (st.members) |m| {
            const off = m.offset orelse continue;
            const l = try m.type.layout(types);
            size = @max(size, off + l.size);
            alignment = @max(alignment, l.alignment);
        }
        for (st.storage) |storage| {
            const backing = try storage.type.layout(types);
            size = @max(size, storage.offset + backing.size);
            alignment = @max(alignment, backing.alignment);
        }
        return .{ .size = std.mem.alignForward(usize, size, alignment), .alignment = alignment };
    }
    pub inline fn cachedLayout(self: *const Self, idx: TypeIdx) Type.LayoutError!Layout {
        const i = @backingInt(idx);
        std.debug.assert(i >= first);
        return self.entries.items[i - first][1];
    }
    pub inline fn get(self: *const Self, idx: TypeIdx) Entry {
        const i = @backingInt(idx);
        std.debug.assert(i >= first);
        return self.entries.items[i - first][0];
    }
};
test "layout" {
    var t = TypeMap.empty;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const int: Type = .{ .raw = .sint };
    try std.testing.expectEqual(@sizeOf(c_int), (try int.layout(&t)).size);
    const ptr = try t.withLevels(a, int, &.{ .{ .@"const" = true, .@"*" = .default }, .{} });
    try std.testing.expectEqual(@sizeOf(*anyopaque), (try ptr.layout(&t)).size);

    const char: Type = .{ .raw = .schar };
    const known_int = try t.withLevels(a, int, &.{.{ .@"comptime" = true }});

    // a function is the compiler's representation of one; a function pointer is an address
    const p = try t.add(a, .{ .fnptr = &.{ int, int } });
    const fnptr: Type = .{ .raw = p };
    try std.testing.expectEqual(@sizeOf(*const fn () callconv(.c) void), (try fnptr.layout(&t)).size);
    try std.testing.expect(t.get(p) == .fnptr);

    // { char; int; comptime int; fn pointer }: the comptime member takes space
    // in each value too (a struct holding one is only known while compiling)
    const Expected = extern struct { c: i8, i: c_int, n: c_int, f: *const fn () callconv(.c) void };
    const s = try t.add(a, .{ .@"struct" = .{ .members = &.{
        .{ .type = char, .name = "c", .offset = @offsetOf(Expected, "c") },
        .{ .type = int, .name = "i", .offset = @offsetOf(Expected, "i") },
        .{ .type = known_int, .name = "n", .offset = @offsetOf(Expected, "n") },
        .{ .type = fnptr, .name = "f", .offset = @offsetOf(Expected, "f") },
    } } });
    const st: Type = .{ .raw = s };
    const l = (try st.layout(&t));
    try std.testing.expectEqual(@sizeOf(Expected), l.size);
    try std.testing.expectEqual(@alignOf(Expected), l.alignment);
}

test "a type map owns the levels used for cached layouts" {
    var map = TypeMap.empty;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const byte: Type = .{ .raw = .uchar };
    const ptr = try map.withLevels(a, byte, &.{ .{ .@"*" = .default }, .{ .@"comptime" = true } });
    const arr = try map.add(a, .{ .arr = .{ .len = 2, .elem = ptr } });
    try std.testing.expectEqual(2 * @sizeOf(*anyopaque), (try map.cachedLayout(arr)).size);
    try std.testing.expect(map.levels(ptr)[1].@"comptime");
    try std.testing.expectEqual(byte, try map.withLevels(a, ptr, &.{.{}}));
    try map.set(a, arr, .{ .arr = .{ .len = 2, .elem = byte } });
    map.relayout(arr);
    try std.testing.expectEqual(2, (try map.cachedLayout(arr)).size);
}

test "aliased byte views preserve the size and alignment of hidden storage" {
    var map = TypeMap.empty;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const byte: Type = .{ .raw = .uchar };
    const word: Type = .{ .raw = .sint };
    const idx = try map.add(a, .{ .@"struct" = .{} });
    try map.set(a, idx, .{ .@"struct" = .{
        .members = &.{
            .{ .name = "byte", .type = byte, .offset = 1 },
            .{ .name = "alias", .type = byte, .offset = 1 },
        },
        .storage = &.{.{ .offset = 0, .type = word }},
    } });
    const layout = try map.cachedLayout(idx);
    try std.testing.expectEqual(@sizeOf(c_int), layout.size);
    try std.testing.expectEqual(@alignOf(c_int), layout.alignment);

    const old = map.get(idx).@"struct";
    try map.set(a, idx, .{ .@"struct" = .{} });
    try std.testing.expectEqual(0, map.get(idx).@"struct".members.len);
    try std.testing.expectEqualStrings("alias", old.members[1].name);
    try std.testing.expectEqual(word, old.storage[0].type);
}
