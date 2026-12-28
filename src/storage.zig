//! Symbolic addresses used only during lowering. Each function has a separate
//! address space. Local IDs are logical allocations, before register reuse.
//! An address can also be relative to a parameter, so a function only needs
//! to be lowered once even when its callers pass different backing storage.
const std = @import("std");
const Reg = @import("ir.zig").IrNode.Reg;
const Allocator = std.mem.Allocator;

pub const Address = struct {
    origin: enum { unknown, local, parameter, loaded_parameter, dynamic, function } = .unknown,
    id: u32 = 0,
    offset: i64 = 0,

    pub fn add(base: Address, bytes: ?i128) Address {
        if (bytes == 0) return base;
        if (base.origin == .unknown or base.origin == .function) return .{};
        const delta = bytes orelse return .{ .origin = .dynamic };
        var result = base;
        result.offset = std.math.cast(i64, base.offset +| delta) orelse return .{ .origin = .dynamic };
        return result;
    }
};

const Slot = struct {
    value: Address = .{},
    allocation: ?u32 = null,
};
// IDs are allocated only when a place is needed. The register holds the
// runtime bytes and is never used as the identity of a field.
const Allocation = struct { reg: Reg, generation: usize };
const Change = struct { slot: Reg, old: Slot };

pub const Mark = struct {
    saved: usize = 0,
    boundary: usize = 0,
    generation: usize = 0,
    allocations: usize = 0,
};

pub const Space = struct {
    slots: std.ArrayList(Slot) = .empty,
    result: Address = .{},
    generation: usize = 0,
    allocations: std.ArrayList(Allocation) = .empty,
    // @typeof and @compiles can temporarily modify existing slots.
    changes: std.ArrayList(Change) = .empty,
    boundary: usize = 0,

    pub fn mark(self: *Space) Mark {
        const m = Mark{
            .saved = self.changes.items.len,
            .boundary = self.boundary,
            .generation = self.generation,
            .allocations = self.allocations.items.len,
        };
        self.boundary = self.slots.items.len;
        return m;
    }

    pub fn restore(self: *Space, m: Mark, len: usize) void {
        while (self.changes.items.len > m.saved) {
            const change = self.changes.pop().?;
            self.slots.items[change.slot] = change.old;
        }
        self.slots.items.len = len;
        self.boundary = m.boundary;
        self.generation = m.generation;
        self.allocations.items.len = m.allocations;
    }

    fn save(self: *Space, a: Allocator, r: Reg) !void {
        if (r < self.boundary) try self.changes.append(a, .{ .slot = r, .old = self.slots.items[r] });
    }

    pub fn get(self: *const Space, r: Reg) Address {
        const slot = self.slots.items[r];
        if (slot.allocation) |id| {
            if (self.allocations.items[id].generation != self.generation) return .{};
        }
        return slot.value;
    }

    // Only for a newly created value. Writes to existing places go through store.
    pub fn define(self: *Space, r: Reg, addr: Address) void {
        self.slots.items[r].value = addr;
    }

    pub fn addressOf(self: *Space, a: Allocator, r: Reg) !Address {
        const slot = &self.slots.items[r];
        if (slot.allocation == null) {
            try self.save(a, r);
            slot.allocation = @intCast(self.allocations.items.len);
            try self.allocations.append(a, .{ .reg = r, .generation = self.generation });
        }
        return .{ .origin = .local, .id = slot.allocation.? };
    }

    pub fn backing(self: *const Space, id: u32) Reg {
        return self.allocations.items[id].reg;
    }

    // A load through a reference parameter is resolved at the call site.
    // The address of a slot and the address stored in it are different.
    pub fn load(self: *const Space, addr: Address) Address {
        if (addr.offset != 0) return .{};
        return switch (addr.origin) {
            .local => self.get(self.backing(addr.id)),
            .parameter => if (self.generation != 0) .{} else .{ .origin = .loaded_parameter, .id = addr.id },
            .dynamic => addr,
            else => .{},
        };
    }

    pub fn invalidate(self: *Space, a: Allocator, r: Reg) !void {
        if (self.get(r).origin == .unknown) return;
        try self.save(a, r);
        self.define(r, .{});
    }

    pub fn store(self: *Space, a: Allocator, r: Reg, indirect: bool) !void {
        if (!indirect) return self.invalidate(a, r);
        const addr = self.get(r);
        if (addr.origin != .local) return self.clobber();
        try self.invalidate(a, self.backing(addr.id));
    }

    // An unknown write can change the contents of any exposed allocation,
    // but never its identity. Invalidate those contents in constant time.
    pub fn clobber(self: *Space) void {
        self.generation += 1;
    }

    pub fn call(self: *Space, callee: ?*const Space, args: []const Reg, dest: Reg) void {
        const target = callee orelse return self.clobber();
        const result = target.result;
        const addr: Address = switch (result.origin) {
            .parameter => self.get(args[result.id]).add(result.offset),
            .loaded_parameter => self.load(self.get(args[result.id])).add(result.offset),
            .dynamic, .function => result,
            // A callee's local storage never belongs to its caller.
            else => .{},
        };
        if (target.generation != 0) self.clobber();
        self.define(dest, addr);
    }
};
