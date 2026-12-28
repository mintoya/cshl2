const std = @import("std");
pub const c = @import("ir_c");
pub const CNodeUnion = c.Ir_node;
const Payload = @FieldType(CNodeUnion, "unnamed_0");

pub const NodeTag = enum(c._enum_Ir_node) {
    mov =
        c.Ir_mov_enum,
    rom =
        c.Ir_rom_enum,
    math =
        c.Ir_math_enum,
    cast =
        c.Ir_cast_enum,
    @"fn" =
        c.Ir_fn_enum,
    call =
        c.Ir_call_enum,
    arg =
        c.Ir_arg_enum,
    ret =
        c.Ir_ret_enum,
    ldp =
        c.Ir_ldp_enum,
    @"if" =
        c.Ir_if_enum,
    @"else" =
        c.Ir_else_enum,
    endif =
        c.Ir_endif_enum,
    loop =
        c.Ir_loop_enum,
    repeat =
        c.Ir_repeat_enum,
    endloop =
        c.Ir_endloop_enum,
    c =
        c.Ir_c_enum,
    pin = c.Ir_pin_enum,
    @"suspend" = c.Ir_suspend_enum,
};

// Zig control-flow convenience; all payload layouts come from C.
pub const IrNode = union(NodeTag) {
    pub const Reg = c.Reg;
    pub const mathKind = c.mathKind;
    pub const movKind = c.movKind;
    /// Copy size bytes from l to r; see movKind in ir.c for address/pointer modes.
    mov: c.Ir_mov,
    /// Read ROM at offset off into register d. There is no global RAM counterpart.
    rom: c.Ir_rom,
    /// Integer/pointer operation: d = l op r. Comparisons may change the result type.
    math: c.Ir_math,
    /// Cast l into d; integers and pointers only. TODO: define UB behavior.
    cast: c.Ir_cast,
    /// Call fn with argument registers args, terminated by Reg_term; result goes into d.
    @"fn": c.Ir_fn,
    /// Begin the alternative branch of the current conditional.
    call: c.Ir_call,
    /// Load function argument idx into register d.
    arg: c.Ir_arg,
    /// Return the value in this register.
    ret: c.Ir_ret,
    /// Take a register address: d = &l. Add an offset afterward to select an element.
    ldp: c.Ir_ldp,
    /// Begin a conditional on this register.
    @"if": c.Ir_if,
    /// Begin a conditional on this register.
    @"else": void,
    /// End the current conditional.
    endif: void,
    /// Begin a loop.
    loop: void,
    /// Repeat a loop; payload is the number of nesting levels to unwind minus one.
    repeat: c.Ir_repeat,
    /// End the current loop.
    endloop: void,
    /// Raw C source as pointer and byte length; no NUL terminator required.
    c: c.Ir_c,
    /// Keep the original register name and storage throughout the function.
    pin: c.Ir_pin,
    /// Return a value now and continue at the next instruction on re-entry.
    @"suspend": c.Ir_suspend,
    pub fn toc(value: @This()) CNodeUnion {
        var result: CNodeUnion = std.mem.zeroes(CNodeUnion);
        switch (value) {
            inline else => |payload, tag| {
                result.tag = @backingInt(tag);
                if (@TypeOf(payload) != void) {
                    result.unnamed_0 = @unionInit(Payload, "Ir_" ++ @tagName(tag), payload);
                }
            },
        }
        return result;
    }
};

pub const Ir = struct {
    loc: *const @import("ast.zig").SrcRef,
    node: IrNode,
};

test "node.toc C-derived instruction payloads" {
    const math = IrNode.toc(.{ .math = .{ .op = c.MathKind_add, .l = 1, .r = 2, .d = 3 } });
    try std.testing.expectEqual(c.Ir_math_enum, math.tag);
    try std.testing.expectEqual(c.MathKind_add, math.unnamed_0.Ir_math.op);
    try std.testing.expectEqual(@as(IrNode.Reg, 3), math.unnamed_0.Ir_math.d);
    const conditional = IrNode.toc(.{ .@"if" = 7 });
    try std.testing.expectEqual(c.Ir_if_enum, conditional.tag);
    try std.testing.expectEqual(@as(IrNode.Reg, 7), conditional.unnamed_0.Ir_if);
    try std.testing.expectEqual(c.Ir_else_enum, IrNode.toc(.@"else").tag);
    try std.testing.expectEqual(c.Ir_endif_enum, IrNode.toc(.endif).tag);
    var args = [_:c.Reg_term]IrNode.Reg{ 1, 2 };
    const call = IrNode.toc(.{ .call = .{ .@"fn" = 3, .d = 4, .args = &args } });
    try std.testing.expect(call.unnamed_0.Ir_call.args == @as([*c]IrNode.Reg, &args));
    const source = "x += 1;";
    const raw = IrNode.toc(.{ .c = .{
        .d = 5,
        .sring = .{ .ptr = source.ptr, .len = source.len },
    } });
    try std.testing.expectEqual(c.Ir_c_enum, raw.tag);
    try std.testing.expectEqual(@as(IrNode.Reg, 5), raw.unnamed_0.Ir_c.d);
    const text = raw.unnamed_0.Ir_c.sring;
    try std.testing.expectEqualStrings(source, text.ptr[0..text.len]);
}

fn allocateTest(regs: []c.Ir_register, comptime len: usize, ir: *const [len]IrNode) void {
    var nodes: [len]CNodeUnion = undefined;
    for (&nodes, ir) |*out, in| out.* = in.toc();
    var parents: [len]c_ulonglong = undefined;
    c.Ir_allocate(regs.ptr, @intCast(regs.len), &nodes, len, &parents);
}

test "frame slots preserve names, addresses, dedicated storage and type identity" {
    var regs = std.mem.zeroes([7]c.Ir_register);
    regs[2].dedicated = 1;
    regs[3].type_id = 1;
    allocateTest(&regs, 9, &.{
        .{ .arg = .{ .idx = 0, .d = 0 } },
        .{ .arg = .{ .idx = 1, .d = 1 } },
        .{ .rom = .{ .off = 0, .d = 2 } },
        .{ .rom = .{ .off = 0, .d = 3 } },
        .{ .rom = .{ .off = 0, .d = 4 } },
        .{ .ldp = .{ .l = 1, .d = 5 } },
        .{ .mov = .{ .kind = c.MOV_VV, .l = 5, .r = 6, .size = 4 } },
        .{ .pin = 0 },
        .{ .ret = 6 },
    });
    for (regs[0..5], 0..) |r, i| try std.testing.expectEqual(i, r.slot);
    try std.testing.expectEqual(4, regs[5].slot);
    try std.testing.expectEqual(6, regs[6].slot);
}

test "outer repeat keeps call operands live across nested loops" {
    var regs = std.mem.zeroes([5]c.Ir_register);
    var args = [_:c.Reg_term]c.Reg{1};
    allocateTest(&regs, 11, &.{
        .{ .@"fn" = .{ .fnid = 0, .d = 0 } },
        .{ .arg = .{ .idx = 0, .d = 1 } },
        .loop,
        .{ .call = .{ .@"fn" = 0, .args = &args, .d = 2 } },
        .loop,
        .{ .rom = .{ .off = 0, .d = 3 } },
        .{ .repeat = 1 },
        .endloop,
        .endloop,
        .{ .rom = .{ .off = 0, .d = 4 } },
        .{ .ret = 4 },
    });
    try std.testing.expectEqual(2, regs[3].slot);
    try std.testing.expectEqual(2, regs[4].slot);
    try std.testing.expectEqual(9, regs[0].last);
    try std.testing.expectEqual(9, regs[1].last);
    try std.testing.expectEqual(1, args[0]);
}

test "an address expires after the final use of its copied pointer" {
    var regs = std.mem.zeroes([6]c.Ir_register);
    regs[1].type_id = 1;
    regs[2].type_id = 1;
    regs[3].type_id = 2;
    allocateTest(&regs, 7, &.{
        .{ .rom = .{ .off = 0, .d = 0 } },
        .{ .ldp = .{ .l = 0, .d = 1 } },
        .{ .mov = .{ .kind = c.MOV_VV, .l = 1, .r = 2, .size = 8 } },
        .{ .rom = .{ .off = 0, .d = 4 } },
        .{ .mov = .{ .kind = c.MOV_PV, .l = 2, .r = 3, .size = 4 } },
        .{ .rom = .{ .off = 0, .d = 5 } },
        .{ .ret = 4 },
    });
    try std.testing.expectEqual(4, regs[4].slot);
    try std.testing.expectEqual(0, regs[5].slot);
}

test "a frame retains a loop-carried pointee and rebuilds its address" {
    var regs = std.mem.zeroes([68]c.Ir_register);
    for (&regs, 0..) |*r, i| {
        r.type_id = i;
        r.size = 4;
    }
    const ir = [_]IrNode{
        .{ .rom = .{ .off = 0, .d = 65 } },
        .{ .ldp = .{ .l = 65, .d = 66 } },
        .loop,
        .{ .mov = .{ .kind = c.MOV_PV, .l = 66, .r = 0, .size = 4 } },
        .{ .@"if" = 0 },
        .{ .@"suspend" = 0 },
        .{ .repeat = 0 },
        .@"else",
        .{ .rom = .{ .off = 0, .d = 67 } },
        .endif,
        .endloop,
        .{ .ret = 67 },
    };
    var nodes: [ir.len]CNodeUnion = undefined;
    for (&nodes, ir) |*out, in| out.* = in.toc();
    var parents: [ir.len]c_ulonglong = undefined;
    var flow: [ir.len]c.Ir_flow = undefined;
    c.Ir_allocate(&regs, regs.len, &nodes, ir.len, &parents);
    c.Ir_frame(&regs, regs.len, &nodes, ir.len, &flow);
    try std.testing.expectEqual(1, regs[65].persistent);
    try std.testing.expectEqual(1, regs[66].rebuild);
    try std.testing.expectEqual(0, regs[66].persistent);
    try std.testing.expectEqual(0, regs[0].persistent);
    try std.testing.expectEqual(0, regs[67].persistent);
}

test "argument slots overlap at entry but can be reused on the last full copy" {
    var regs = std.mem.zeroes([4]c.Ir_register);
    for (&regs) |*r| r.size = 16;
    const body = [_]IrNode{
        .{ .arg = .{ .idx = 0, .d = 0 } },
        .{ .arg = .{ .idx = 1, .d = 1 } },
        .{ .mov = .{ .kind = c.MOV_VV, .l = 1, .r = 2, .size = 16 } },
        .{ .@"suspend" = 2 },
        .{ .rom = .{ .off = 0, .d = 3 } },
        .{ .ret = 3 },
    };
    allocateTest(&regs, body.len, &body);
    try std.testing.expectEqual(0, regs[0].slot);
    try std.testing.expectEqual(1, regs[1].slot);
    try std.testing.expectEqual(1, regs[2].slot);
    try std.testing.expectEqual(1, regs[3].slot);
}

test "partial moves and copies of still-live arguments need distinct storage" {
    var regs = std.mem.zeroes([2]c.Ir_register);
    for (&regs) |*r| r.size = 8;
    var body = [_]IrNode{
        .{ .arg = .{ .idx = 0, .d = 0 } },
        .{ .mov = .{ .kind = c.MOV_VV, .l = 0, .r = 1, .size = 8 } },
        .{ .@"suspend" = 1 },
        .{ .ret = 0 },
    };
    allocateTest(&regs, body.len, &body);
    try std.testing.expectEqual(1, regs[1].slot);
    body[1].mov.size = 4;
    body[3].ret = 1;
    allocateTest(&regs, body.len, &body);
    try std.testing.expectEqual(1, regs[1].slot);
}
