//! Register storage shared by stack locals and caller-owned frames.
const std = @import("std");
const lower = @import("lower.zig");
const ir = @import("ir.zig");
const c = ir.c;
const types = @import("types.zig");
const State = lower.State;
const Version = lower.Version;
const Type = types.Type;

pub const Slots = struct {
    regs: []const c.Ir_register = &.{},

    pub fn get(self: Slots, r: u32) u32 {
        return if (self.regs.len == 0 or r == c.Reg_term) r else self.regs[r].slot;
    }
};

pub fn allocate(a: std.mem.Allocator, s: *State, v: *Version, external: bool) !Slots {
    const regs = try a.alloc(c.Ir_register, v.regs.items.len);
    for (regs, v.regs.items) |*r, t| {
        r.type_id = (@as(u64, @backingInt(t.raw)) << 32) | @as(u32, @bitCast(t.decorators));
        r.size = if (external) try s.size(t) else 0;
        r.dedicated = @intFromBool((t.raw == .void and !s.isPtr(t)) or s.levels(t)[0].@"volatile");
    }
    const nodes = try a.alloc(ir.CNodeUnion, v.ir.items.len);
    for (nodes, v.ir.items) |*n, it| n.* = it.node.toc();
    const parents = try a.alloc(c_ulonglong, nodes.len);
    c.Ir_allocate(regs.ptr, @intCast(regs.len), nodes.ptr, nodes.len, parents.ptr);
    if (external) {
        const flow = try a.alloc(c.Ir_flow, nodes.len);
        c.Ir_frame(regs.ptr, @intCast(regs.len), nodes.ptr, nodes.len, flow.ptr);
    }
    return .{ .regs = regs };
}

pub fn writable(s: *State, t: Type) lower.Error!Type {
    const lv = s.levels(t);
    if (!lv[0].@"const") return t;
    const nl = try s.a.dupe(types.Decor, lv);
    nl[0].@"const" = false;
    return s.withLevels(t, nl);
}

/// Only the resume position precedes the captured arguments and saved locals.
pub const first_register = 1;

const Field = struct { T: Type, off: usize };

pub const Frame = struct {
    fields: []const Field,
    T: Type,
    slots: Slots,
    signature: Type,
};

/// A coroutine step takes only its instance by reference.
pub fn make(s: *State, v: *Version) lower.Error!void {
    std.debug.assert(v.coroutine and v.framed == null);
    var scratch = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer scratch.deinit();
    const slots = try allocate(scratch.allocator(), s, v, true);
    // PC 0 starts execution, 1 means exhausted, and 2 onward resume yields.
    var fields: std.ArrayList(Field) = .empty;
    const pc = s.mk(.uint);
    var layout = try s.layout(pc);
    try fields.append(s.a, .{ .T = pc, .off = 0 });
    for (v.regs.items, 0..) |t, k| {
        if (slots.regs[k].persistent == 0 or slots.get(@intCast(k)) != k or (t.raw == .void and !s.isPtr(t))) continue;
        const rt = try writable(s, t);
        const l = try s.layout(rt);
        const off = std.mem.alignForward(usize, layout.size, l.alignment);
        try fields.append(s.a, .{ .T = rt, .off = off });
        layout.size = off + l.size;
        layout.alignment = @max(layout.alignment, l.alignment);
    }
    layout.size = std.mem.alignForward(usize, layout.size, layout.alignment);
    const T = s.mk(try s.types.add(s.a, &s.decors, .{ .coroutine = .{ .version = v.id, .layout = layout } }));
    const args = try s.a.alloc(Type, 1);
    args[0] = try s.ptrTo(T);
    var ref = T;
    ref.decorators.@"&" = true;
    const frame = try s.a.create(Frame);
    frame.* = .{
        .T = T,
        .fields = fields.items,
        .slots = .{ .regs = try s.a.dupe(c.Ir_register, slots.regs) },
        .signature = try s.fnptrOf(&.{ref}, v.ret),
    };
    v.args = args;
    v.framed = frame;
}
