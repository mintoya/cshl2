//! Register reuse: an optional pass over a lowered function version. Every
//! value lowering makes gets a register of its own, so a function has as many
//! as it has values; this gives registers of one C type whose lives don't
//! overlap the same one. Nothing else depends on it: run it or don't, the
//! program means the same.
//!
//! A register is live where what's in it may still be read. The IR's control
//! flow is structured (if/else/endif, loop/repeat/endloop), so liveness is one
//! backward dataflow over its nodes. Two registers interfere when one is
//! written where the other is live; ones that don't can share.
//!
//! Some registers keep their own: one whose address is taken (ldp: what
//! points into it is beyond what this sees), one named in @c's text (the text
//! says r7, and r7 it stays), and a volatile one (every access is its own).
const std = @import("std");
const lower = @import("lower.zig");
const State = lower.State;
const Version = lower.Version;
const types = @import("types.zig");
const Type = types.Type;
const Decor = types.Decor;
const cir = @import("ir.zig").c;

const Bits = std.DynamicBitSetUnmanaged;
const Reg = u32;
const term: Reg = cir.Reg_term;

/// Every function version s will put in C.
pub fn all(s: *State) lower.Error!void {
    for (s.versions.items) |v| if (v.done and v.base == null and v != s.init) try run(s, v);
    try run(s, s.init);
}

/// v's registers, reused where their lives allow
pub fn run(s: *State, v: *Version) lower.Error!void {
    const a = s.a;
    const ir = v.ir.items;
    const nr = v.regs.items.len;
    if (nr < 2 or ir.len == 0) return;

    // what each node reads and writes. a write that may not cover the whole
    // register (a mov of fewer bytes) also reads it: what it doesn't cover stays
    const uses = try a.alloc([]const Reg, ir.len);
    const defs = try a.alloc(?Reg, ir.len);
    const kills = try a.alloc(bool, ir.len);
    var pinned = try Bits.initEmpty(a, nr);
    for (v.regs.items, 0..) |t, k| if (isVoid(s, t) or s.levels(t)[0].@"volatile") pinned.set(k);

    for (ir, 0..) |it, i| {
        var u: std.ArrayList(Reg) = .empty;
        var d: ?Reg = null;
        var kill = true;
        switch (it.node) {
            .mov => |m| if (m.size != 0) {
                const dp = m.kind == cir.MOV_VP or m.kind == cir.MOV_PP;
                try u.append(a, m.l);
                if (dp) try u.append(a, m.r) else {
                    d = m.r;
                    kill = m.size >= try s.size(v.regs.items[m.r]);
                }
            },
            .rom => |r| d = r.d,
            .math => |m| {
                try u.append(a, m.l);
                try u.append(a, m.r);
                d = m.d;
            },
            .cast => |c| {
                try u.append(a, c.l);
                d = c.d;
            },
            .@"fn" => |f| d = f.d,
            .call => |c| {
                try u.append(a, c.@"fn");
                var k: usize = 0;
                while (c.args[k] != term) : (k += 1) try u.append(a, c.args[k]);
                d = c.d;
            },
            .arg => |x| d = x.d,
            .ret => |r| if (r != term) try u.append(a, r),
            .ldp => |x| {
                pinned.set(x.l);
                try u.append(a, x.l);
                d = x.d;
            },
            .@"if" => |r| try u.append(a, r),
            .c => |x| {
                // the registers its text names: rN, as a whole word
                const text = x.sring.ptr[0..x.sring.len];
                var k: usize = 0;
                while (k < text.len) : (k += 1) {
                    if (text[k] != 'r' or (k > 0 and isWord(text[k - 1]))) continue;
                    var e = k + 1;
                    while (e < text.len and std.ascii.isDigit(text[e])) e += 1;
                    if (e == k + 1 or (e < text.len and isWord(text[e]))) continue;
                    const n = std.fmt.parseInt(Reg, text[k + 1 .. e], 10) catch continue;
                    if (n < nr) pinned.set(n);
                }
                d = x.d;
            },
            .@"else", .endif, .loop, .repeat, .endloop => {},
        }
        // a void register is never declared: it's no one's place
        if (d) |r| if (isVoid(s, v.regs.items[r])) {
            d = null;
        };
        var w: usize = 0;
        for (u.items) |r| if (!isVoid(s, v.regs.items[r])) {
            u.items[w] = r;
            w += 1;
        };
        uses[i] = u.items[0..w];
        defs[i] = d;
        kills[i] = kill;
    }

    // where control goes after each node, as cgen writes it
    const succ = try a.alloc([2]?u32, ir.len);
    {
        var ifs: std.ArrayList(u32) = .empty;
        var loops: std.ArrayList(u32) = .empty;
        // an if's else, and its endif: found when they come
        const else_of = try a.alloc(?u32, ir.len);
        const end_of = try a.alloc(u32, ir.len);
        @memset(else_of, null);
        for (ir, 0..) |it, i| switch (it.node) {
            .@"if" => try ifs.append(a, @intCast(i)),
            .@"else" => else_of[ifs.items[ifs.items.len - 1]] = @intCast(i),
            .endif => {
                const f = ifs.pop().?;
                end_of[f] = @intCast(i);
                if (else_of[f]) |e| end_of[e] = @intCast(i);
            },
            else => {},
        };
        for (ir, 0..) |it, i| {
            const next: ?u32 = if (i + 1 < ir.len) @intCast(i + 1) else null;
            succ[i] = switch (it.node) {
                // into the then, or past the else (to its first node, or the endif)
                .@"if" => .{ next, if (else_of[i]) |e| e + 1 else end_of[i] },
                // the then's end: on past the else's code
                .@"else" => .{ end_of[i], null },
                .ret => .{ null, null },
                .repeat => |up| .{ loops.items[loops.items.len - 1 - @as(usize, up)], null },
                else => .{ next, null },
            };
            switch (it.node) {
                .loop => try loops.append(a, @intCast(i)),
                .endloop => _ = loops.pop(),
                else => {},
            }
        }
    }

    // live before and after each node, to a fixed point, backward
    const live_in = try a.alloc(Bits, ir.len);
    const live_out = try a.alloc(Bits, ir.len);
    for (live_in, live_out) |*x, *y| {
        x.* = try Bits.initEmpty(a, nr);
        y.* = try Bits.initEmpty(a, nr);
    }
    var tmp = try Bits.initEmpty(a, nr);
    var changed = true;
    while (changed) {
        changed = false;
        var i = ir.len;
        while (i > 0) {
            i -= 1;
            tmp.unsetAll();
            for (succ[i]) |sx| if (sx) |n| tmp.setUnion(live_in[n]);
            if (!tmp.eql(live_out[i])) {
                live_out[i].unsetAll();
                live_out[i].setUnion(tmp);
            }
            if (defs[i]) |d| if (kills[i]) tmp.unset(d);
            for (uses[i]) |r| tmp.set(r);
            if (!tmp.eql(live_in[i])) {
                live_in[i].unsetAll();
                live_in[i].setUnion(tmp);
                changed = true;
            }
        }
    }

    // who can't share with whom
    const inter = try a.alloc(Bits, nr);
    for (inter) |*x| x.* = try Bits.initEmpty(a, nr);
    const edge = struct {
        fn f(g: []Bits, x: usize, y: usize) void {
            if (x == y) return;
            g[x].set(y);
            g[y].set(x);
        }
    }.f;
    for (ir, 0..) |it, i| {
        const d = defs[i] orelse continue;
        var lit = live_out[i].iterator(.{});
        while (lit.next()) |r| edge(inter, d, r);
        // a mov's two sides are never one place: memcpy's mustn't overlap
        if (it.node == .mov) for (uses[i]) |r| edge(inter, d, r);
    }
    // live when it starts, all of them at once
    {
        var x = live_in[0].iterator(.{});
        while (x.next()) |r| {
            var y = live_in[0].iterator(.{});
            while (y.next()) |q| edge(inter, r, q);
        }
    }

    // each register, in order, into the first place of its type that's free
    // of everything it interferes with; a place is the register it's first
    const place = try a.alloc(Reg, nr);
    const slots = try a.alloc(Bits, nr);
    var keys: std.AutoHashMapUnmanaged(u64, std.ArrayList(Reg)) = .empty;
    for (0..nr) |k| {
        place[k] = @intCast(k);
        if (pinned.isSet(k)) continue;
        const key = try typeKey(s, v.regs.items[k]);
        const gop = try keys.getOrPut(a, key);
        if (!gop.found_existing) gop.value_ptr.* = .empty;
        for (gop.value_ptr.items) |p| {
            if (overlaps(slots[p], inter[k])) continue;
            place[k] = p;
            slots[p].set(k);
            break;
        } else {
            slots[k] = try Bits.initEmpty(a, nr);
            slots[k].set(k);
            try gop.value_ptr.append(a, @intCast(k));
        }
    }

    // the IR, with each register its place's; the rest go undeclared
    for (v.ir.items) |*it| switch (it.node) {
        .mov => |*m| {
            m.l = place[m.l];
            m.r = place[m.r];
        },
        .rom => |*r| r.d = place[r.d],
        .math => |*m| {
            m.l = place[m.l];
            m.r = place[m.r];
            m.d = place[m.d];
        },
        .cast => |*c| {
            c.l = place[c.l];
            c.d = place[c.d];
        },
        .@"fn" => |*f| f.d = place[f.d],
        .call => |*c| {
            c.@"fn" = place[c.@"fn"];
            c.d = place[c.d];
            // the args are shared with nothing else: copied, not changed in place
            var k: usize = 0;
            while (c.args[k] != term) : (k += 1) {}
            const args = try a.allocSentinel(Reg, k, term);
            for (args, 0..) |*x, j| x.* = place[c.args[j]];
            c.args = args.ptr;
        },
        .arg => |*x| x.d = place[x.d],
        .ret => |*r| if (r.* != term) {
            r.* = place[r.*];
        },
        .ldp => |*x| {
            x.l = place[x.l];
            x.d = place[x.d];
        },
        .@"if" => |*r| r.* = place[r.*],
        .c => |*x| x.d = place[x.d],
        .@"else", .endif, .loop, .repeat, .endloop => {},
    };
    const void_t = s.mk(.void);
    for (place, 0..) |p, k| if (p != k) {
        v.regs.items[k] = void_t;
    };
}

fn overlaps(x: Bits, y: Bits) bool {
    const n = (x.bit_length + @bitSizeOf(Bits.MaskInt) - 1) / @bitSizeOf(Bits.MaskInt);
    for (x.masks[0..n], y.masks[0..n]) |p, q| if (p & q != 0) return true;
    return false;
}

fn isWord(ch: u8) bool {
    return std.ascii.isAlphanumeric(ch) or ch == '_';
}

fn isVoid(s: *State, t: Type) bool {
    return t.raw == .void and !s.isPtr(t);
}

/// registers C declares as the same type have the same key: cgen drops a
/// register's own const, & and comptime
fn typeKey(s: *State, t: Type) lower.Error!u64 {
    var x = t;
    x.decorators.@"&" = false;
    x.decorators.@"comptime" = false;
    x.decorators.rest = false;
    const lv = s.levels(x);
    if (lv[0].@"const") {
        const nl = try s.a.dupe(Decor, lv);
        nl[0].@"const" = false;
        x = try s.withLevels(x, nl);
    }
    return @as(u64, @backingInt(x.raw)) << 32 | @as(u64, x.decorators.decor);
}
