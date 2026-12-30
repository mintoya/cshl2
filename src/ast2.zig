const std = @import("std");
const List = std.ArrayList;
const Types = @import("types.zig");
pub const FileItem = union(enum) {
    disk: struct {
        filename: [:0]const u8,
        content: []const u8,
    },
    memory: List(u8),
};
pub const SrcRef = struct {
    src: *const FileItem,
    off: u32,
    len: u32,
};
pub const Ast = union(enum(u8)) {
    nil: SrcRef,
    id: SrcRef,
    val: struct { Types.TypeIdx, [*]u8 },
    call: []const Ast,
};

