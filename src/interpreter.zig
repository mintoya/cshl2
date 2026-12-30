//! Predecode one closed IR version into frame-relative instructions. Direct
//! calls get disjoint slots in the same frame. No host pointer is executable:
//! ldp and pointer casts describe local storage, indexed only after a check.
const std = @import("std");
const lower = @import("lower.zig");
const State = lower.State;
const types = @import("types.zig");
const Type = types.Type;
const B = types.BuiltinTypes;
const ir = @import("ir.zig");
const c = ir.c;
const ops = @import("ops.zig");
const Error = lower.Error || error{Unsupported};
pub const max_frame = 16 * 1024 * 1024;
const max_ops = 65536;

pub const Slot = struct {
    off: u32,
    size: u32,
    raw: types.TypeIdx,

    pub fn signed(s: Slot) bool {
        return State.isSigned(.{ .raw = s.raw });
    }

    fn bytes(s: Slot, frame: []u8) []u8 {
        return frame[s.off..][0..s.size];
    }

    fn get(s: Slot, frame: []u8) i128 {
        return State.readC(.{ .raw = s.raw }, frame.ptr + s.off);
    }

    fn put(s: Slot, frame: []u8, x: i128) void {
        State.writeC(.{ .raw = s.raw }, frame.ptr + s.off, x);
    }
};

pub const Instruction = union(enum) {
    literal: struct { dst: Slot, value: i128 },
    zero: Slot,
    copy: struct { src: Slot, dst: Slot },
    cast: struct { src: Slot, dst: Slot },
    math: struct { op: B, lhs: Slot, rhs: Slot, dst: Slot },
    index: struct { src: Slot, dst: Slot, len: u32 },
    byte: struct { array: Slot, index: Slot, value: Slot, store: bool },
    branch: struct { cond: Slot, target: usize },
    jump: usize,
};

pub const Program = struct {
    frame: []u8,
    inputs: []const Slot,
    output: Slot,
    instructions: []const Instruction,

    pub fn run(p: *Program, values: []const lower.Val, result: [*]u8) bool {
        @memset(p.frame, 0);
        for (p.inputs, values) |slot, v| @memcpy(slot.bytes(p.frame), v.loc.mem[0..slot.size]);
        if (!interpret(p.instructions, p.frame)) return false;
        @memcpy(result[0..p.output.size], p.output.bytes(p.frame));
        return true;
    }
};

fn interpret(code: []const Instruction, frame: []u8) bool {
    var pc: usize = 0;
    while (pc < code.len) {
        const op = &code[pc];
        pc += 1;
        switch (op.*) {
            .literal => |k| k.dst.put(frame, k.value),
            .zero => |d| @memset(d.bytes(frame), 0),
            .copy => |m| @memcpy(m.dst.bytes(frame), m.src.bytes(frame)),
            .cast => |m| {
                const x = m.src.get(frame);
                m.dst.put(frame, if (m.dst.raw == .bool) @intFromBool(x != 0) else x);
            },
            .math => |m| {
                const x = ops.cMath(m.op, .{ .raw = m.lhs.raw }, m.lhs.get(frame), m.rhs.get(frame)) orelse return false;
                m.dst.put(frame, x);
            },
            .index => |m| {
                const n = m.src.get(frame);
                if (n < 0 or n >= m.len) return false;
                m.dst.put(frame, n);
            },
            .byte => |m| {
                const n = m.index.get(frame);
                if (n < 0 or n >= m.array.size) return false;
                const b = &m.array.bytes(frame)[@intCast(n)];
                if (m.store) b.* = frame[m.value.off] else frame[m.value.off] = b.*;
            },
            .branch => |b| if (frame[b.cond.off] == 0) {
                pc = b.target;
            },
            .jump => |to| pc = to,
        }
    }
    return true;
}

fn scalar(s: *State, t: Type) bool {
    return !s.isPtr(t) and (t.raw == .bool or s.isCInt(t));
}

fn operator(kind: c.mathKind) Error!B {
    inline for ([_]B{ .@"+", .@"-", .@"*", .@"/", .@"%", .band, .bor, .bxor, .shl, .shr, .@"==", .@"!=", .@"<", .@"<=", .@">", .@">=", .@"<=>", .@"and", .@"or", .xor }) |b| {
        if (ops.mathKind(b) == kind) return b;
    }
    return error.Unsupported;
}

const Location = struct { base: Slot, index: ?Slot = null };
const Register = struct {
    slot: Slot,
    ptr: ?Location = null,
    func: ?*lower.Version = null,

    fn place(reg: Register, indirect: bool) Error!Location {
        if (indirect) return reg.ptr orelse error.Unsupported;
        if (reg.ptr != null or reg.func != null or reg.slot.size == 0) return error.Unsupported;
        return .{ .base = reg.slot };
    }
};

const Builder = struct {
    state: *State,
    size: u32 = 0,
    code: std.ArrayList(Instruction) = .empty,
    budget: usize = max_ops,

    fn slot(b: *Builder, t: Type) Error!Slot {
        const s = b.state;
        const n = try s.size(t);
        if (n > max_frame - b.size) return error.Unsupported;
        const result: Slot = .{ .off = b.size, .size = @intCast(n), .raw = t.raw };
        b.size += result.size;
        return result;
    }

    fn add(b: *Builder, i: Instruction) Error!void {
        try b.code.append(b.state.a, i);
    }

    fn move(b: *Builder, from: Location, to: Location, size: u64) Error!void {
        if (from.index != null or to.index != null) {
            if (size != 1 or (from.index != null and to.index != null)) return error.Unsupported;
            const store = to.index != null;
            const a = if (store) to else from;
            const v = if (store) from else to;
            if (v.base.size != 1 or a.base.size == 0) return error.Unsupported;
            try b.add(.{ .byte = .{ .array = a.base, .index = a.index.?, .value = v.base, .store = store } });
        } else {
            if (size != from.base.size or size != to.base.size) return error.Unsupported;
            if (from.base.off != to.base.off) try b.add(.{ .copy = .{ .src = from.base, .dst = to.base } });
        }
    }

    fn version(b: *Builder, v: *lower.Version, args: []const Slot, depth: usize) Error!Slot {
        const s = b.state;
        if (!v.done or v.coroutine or depth > 32 or v.ir.items.len > b.budget or v.args.len != args.len) return error.Unsupported;
        b.budget -= v.ir.items.len;
        const regs = try s.a.alloc(Register, v.regs.items.len);
        const ts = v.regs.items;
        for (regs, ts) |*r, t| {
            if (!scalar(s, t) and !s.isPtr(t)) {
                const e = s.entry(t) orelse return error.Unsupported;
                if (e != .fnptr and !(e == .arr and s.plainIs(e.arr.elem, .uchar))) return error.Unsupported;
            }
            r.* = .{ .slot = try b.slot(t) };
        }
        var branches: std.ArrayList(usize) = .empty;
        var loops: std.ArrayList(usize) = .empty;
        for (v.ir.items, 0..) |ins, k| switch (ins.node) {
            .arg => |a| {
                if (a.idx >= args.len) return error.Unsupported;
                try b.move(.{ .base = args[a.idx] }, try regs[a.d].place(false), args[a.idx].size);
            },
            .rom => |r| {
                const dst = regs[r.d].slot;
                if (s.isPtr(ts[r.d]) or r.off + dst.size > s.rom.items.len) return error.Unsupported;
                const bytes = s.rom.items[r.off..][0..dst.size];
                if (scalar(s, ts[r.d])) {
                    try b.add(.{ .literal = .{ .dst = dst, .value = State.readC(ts[r.d], bytes.ptr) } });
                } else if (std.mem.allEqual(u8, bytes, 0)) try b.add(.{ .zero = dst }) else return error.Unsupported;
            },
            .ldp => |m| regs[m.d].ptr = try regs[m.l].place(false),
            .mov => |m| {
                if (m.size == 0) continue;
                const src = try regs[m.l].place(m.kind == c.MOV_PV or m.kind == c.MOV_PP);
                const dst = try regs[m.r].place(m.kind == c.MOV_VP or m.kind == c.MOV_PP);
                try b.move(src, dst, m.size);
            },
            .cast => |m| {
                if (s.isPtr(ts[m.d]) and s.isPtr(ts[m.l])) {
                    regs[m.d].ptr = regs[m.l].ptr orelse return error.Unsupported;
                } else if (scalar(s, ts[m.d]) and scalar(s, ts[m.l])) {
                    try b.add(.{ .cast = .{ .src = regs[m.l].slot, .dst = regs[m.d].slot } });
                } else return error.Unsupported;
            },
            .math => |m| {
                const op = try operator(m.op);
                if (!scalar(s, ts[m.r])) return error.Unsupported;
                if (s.isPtr(ts[m.l])) {
                    const ref = regs[m.l].ptr orelse return error.Unsupported;
                    if (op != .@"+" or ref.index != null or !s.isPtr(ts[m.d]) or ts[m.d].raw != .uchar or ts[m.r].raw != .ulonglong) return error.Unsupported;
                    const index = regs[m.d].slot;
                    if (index.size != 8) return error.Unsupported;
                    var saved = index;
                    saved.raw = .ulonglong;
                    // @get checks the index even if its result is discarded.
                    try b.add(.{ .index = .{ .src = regs[m.r].slot, .dst = saved, .len = ref.base.size } });
                    regs[m.d].ptr = .{ .base = ref.base, .index = saved };
                } else {
                    if (!scalar(s, ts[m.l]) or !scalar(s, ts[m.d])) return error.Unsupported;
                    try b.add(.{ .math = .{ .op = op, .lhs = regs[m.l].slot, .rhs = regs[m.r].slot, .dst = regs[m.d].slot } });
                }
            },
            .@"fn" => |f| regs[f.d].func = s.versions.items[f.fnid],
            .call => |m| {
                const callee = regs[m.@"fn"].func orelse return error.Unsupported;
                const passed = try s.a.alloc(Slot, callee.args.len);
                for (passed, 0..) |*a, j| {
                    if (m.args[j] == c.Reg_term) return error.Unsupported;
                    a.* = (try regs[m.args[j]].place(false)).base;
                }
                if (m.args[passed.len] != c.Reg_term) return error.Unsupported;
                const returned = try b.version(callee, passed, depth + 1);
                try b.move(.{ .base = returned }, try regs[m.d].place(false), returned.size);
            },
            .@"if" => |r| {
                if (ts[r].raw != .bool or s.isPtr(ts[r])) return error.Unsupported;
                try branches.append(s.a, b.code.items.len);
                try b.add(.{ .branch = .{ .cond = regs[r].slot, .target = 0 } });
            },
            .@"else" => {
                const at = branches.pop() orelse return error.Unsupported;
                b.code.items[at].branch.target = b.code.items.len + 1;
                try branches.append(s.a, b.code.items.len);
                try b.add(.{ .jump = 0 });
            },
            .endif => {
                const at = branches.pop() orelse return error.Unsupported;
                switch (b.code.items[at]) {
                    .branch => |*br| br.target = b.code.items.len,
                    .jump => |*j| j.* = b.code.items.len,
                    else => return error.Unsupported,
                }
            },
            .loop => try loops.append(s.a, b.code.items.len),
            .repeat => |up| {
                if (up >= loops.items.len) return error.Unsupported;
                try b.add(.{ .jump = loops.items[loops.items.len - 1 - up] });
            },
            .endloop => _ = loops.pop() orelse return error.Unsupported,
            .pin => {},
            .ret => |r| {
                if (r == c.Reg_term or k + 1 != v.ir.items.len or branches.items.len != 0 or loops.items.len != 0 or s.isPtr(ts[r])) return error.Unsupported;
                return (try regs[r].place(false)).base;
            },
            else => return error.Unsupported,
        };
        return error.Unsupported;
    }
};

pub fn prepare(s: *State, v: *lower.Version, a: std.mem.Allocator) Error!Program {
    var b: Builder = .{ .state = s };
    const inputs = try s.a.alloc(Slot, v.args.len);
    for (inputs, v.args) |*slot, t| slot.* = try b.slot(t);
    const output = try b.version(v, inputs, 0);
    if (output.size != try s.size(v.ret)) return error.Unsupported;
    return .{
        .frame = try a.alloc(u8, b.size),
        .inputs = try a.dupe(Slot, inputs),
        .output = output,
        .instructions = try a.dupe(Instruction, b.code.items),
    };
}
