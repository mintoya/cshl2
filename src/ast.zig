const std = @import("std");
const List = std.ArrayList;
pub const FileItem = union(enum) {
    disk: struct {
        filename: [:0]const u8,
        content: []const u8,
    },
    memory: List(u8),
    pub fn fromfileAlloc(alloc: std.mem.Allocator, io: std.Io, name: [:0]const u8) !@This() {
        return .{ .disk = .{
            .filename = name,
            .content = try std.Io.Dir.readFileAlloc(
                std.Io.Dir.cwd(),
                io,
                name,
                alloc,
                .limited(std.math.maxInt(u32)),
            ),
        } };
    }
    pub fn bytes(self: *const @This()) []const u8 {
        return switch (self.*) {
            .disk => |disk| disk.content,
            .memory => |memory| memory.items,
        };
    }
};
pub const SrcRef = struct {
    src: *const FileItem,
    off: u32,
    len: u32,
    // Store absence in the file pointer without adding a tag to the span.
    pub const Optional = struct {
        src: ?*const FileItem = null,
        off: u32 = 0,
        len: u32 = 0,

        pub fn init(ref: ?SrcRef) Optional {
            const r = ref orelse return .{};
            return .{ .src = r.src, .off = r.off, .len = r.len };
        }

        pub fn get(self: Optional) ?SrcRef {
            return .{ .src = self.src orelse return null, .off = self.off, .len = self.len };
        }
    };

    pub fn gets(self: @This()) []const u8 {
        return self.src.bytes()[self.off .. self.len + self.off];
    }
};
const Types = @import("types.zig");
const State = @import("lower.zig").State;
const fmtV = @import("fmt.zig").fmtV;
pub const Ast = union(enum(u8)) {
    nil: SrcRef, // trailing null in {} is meaning ful, {1;}-> void, {1} 1
    id: SrcRef,
    val: *const Value,
    call: []const Ast,

    // Keep the source and typed storage together without enlarging every call and id.
    pub const Value = struct {
        ty: Types.Type,
        data: [*]u8,
        src: SrcRef.Optional,

        pub fn value(v: *const Value) @import("lower.zig").Val {
            return .{ .T = v.ty, .loc = .{ .mem = v.data } };
        }
    };

    pub fn fromValue(a: std.mem.Allocator, v: @import("lower.zig").Val, src: ?SrcRef) std.mem.Allocator.Error!Ast {
        const payload = try a.create(Value);
        payload.* = .{ .ty = v.T, .data = v.loc.mem, .src = .init(src) };
        return .{ .val = payload };
    }

    pub fn fmt(self: Ast, state: *State) Formatter {
        return .{ .node = self, .state = state };
    }

    pub const Formatter = struct {
        node: Ast,
        state: *State,

        pub fn format(self: Formatter, w: *std.Io.Writer) std.Io.Writer.Error!void {
            try self.node.write(self.state, w);
        }
    };

    fn write(self: Ast, state: *State, w: *std.Io.Writer) std.Io.Writer.Error!void {
        switch (self) {
            .val => |v| try fmtV(state, v.value()).format(w),
            .nil => try w.writeAll("nul"),
            .id => |s| try w.writeAll(s.gets()),
            .call => |items| {
                try w.writeByte('(');
                for (items, 0..) |item, i| {
                    if (i != 0) try w.writeByte(' ');
                    try item.write(state, w);
                }
                try w.writeByte(')');
            },
        }
    }
};
test "srcref gets" {
    var bytes = "hello world".*;
    var buffer: FileItem = .{ .memory = .initBuffer(&bytes) };
    buffer.memory.items.len = bytes.len;
    const bifref: SrcRef = .{ .src = &buffer, .len = 4, .off = 1 };
    try std.testing.expect(std.mem.eql(
        u8,
        "ello",
        bifref.gets(),
    ));
}

test "format nested calls with embedded values" {
    var state: State = .{ .a = std.testing.allocator, .io = std.testing.io };
    const file: FileItem = .{ .disk = .{ .filename = "test", .content = " fn" } };
    const src: SrcRef = .{ .src = &file, .off = 1, .len = 2 };
    var n: i32 = -42;
    const inner = [_]Ast{ .{ .id = src }, .{ .val = &.{ .ty = .{ .raw = .sint }, .data = std.mem.asBytes(&n), .src = .{} } } };
    const outer = [_]Ast{ .{ .call = &inner }, .{ .nil = src } };
    const node: Ast = .{ .call = &outer };
    try std.testing.expectFmt("((fn -42) nul)", "{f}", .{node.fmt(&state)});
}

test "optional source spans use the file pointer for absence" {
    try std.testing.expectEqual(@sizeOf(SrcRef), @sizeOf(SrcRef.Optional));
    if (@sizeOf(usize) == 8) try std.testing.expectEqual(32, @sizeOf(Ast.Value));
    try std.testing.expect(SrcRef.Optional.init(null).get() == null);
    const file: FileItem = .{ .memory = .empty };
    const empty: SrcRef = .{ .src = &file, .off = 0, .len = 0 };
    try std.testing.expectEqual(empty, SrcRef.Optional.init(empty).get().?);
}
