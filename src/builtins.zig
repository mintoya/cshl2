//! What each builtin does once its arguments are evaluated.
const std = @import("std");
const Allocator = std.mem.Allocator;
const List = std.ArrayList;
const astm = @import("ast.zig");
const Ast = astm.Ast;
const SrcRef = astm.SrcRef;
const types = @import("types.zig");
const Type = types.Type;
const TypeIdx = types.TypeIdx;
const TypeMap = types.TypeMap;
const Decor = types.Decor;
const B = types.BuiltinTypes;
const irm = @import("ir.zig");
const Reg = irm.IrNode.Reg;
const cir = irm.c;
const BigConst = std.math.big.int.Const;
const BigM = std.math.big.int.Managed;
const lower = @import("lower.zig");
const State = lower.State;
const Val = lower.Val;
const Version = lower.Version;
const Scope = lower.Scope;
const Function = lower.Function;
const Arg = lower.Arg;
const Error = lower.Error;
const ops = @import("ops.zig");
const builtins = @import("builtins.zig");
const call = @import("call.zig");
const quote = @import("quote.zig");
const fmt = @import("fmt.zig");
const deref = State.deref;
const known = State.known;
const rd = State.rd;
const readC = State.readC;
const writeC = State.writeC;
const fitsC = State.fitsC;
const readPtr = State.readPtr;
const regVal = State.regVal;
const srcOf = State.srcOf;
const isId = State.isId;
const isSigned = State.isSigned;
const isUser = State.isUser;
const find = State.find;
const teq = State.teq;
const builtinNamed = State.builtinNamed;
const Field = State.Field;
const CallSt = lower.CallSt;
const ApplySt = lower.ApplySt;
const QuoteSt = lower.QuoteSt;
const BargsSt = lower.BargsSt;
const FileSt = lower.FileSt;
const MethodSt = lower.MethodSt;

pub fn want(self: *State, vs: []const Val, n: usize, b: B, at: ?SrcRef) Error!void {
    if (vs.len != n) return self.fail(at, "@{s} takes {d} argument{s}, not {d}", .{ @tagName(b), n, if (n == 1) "" else "s", vs.len });
}

/// a member's name: a name, or one in parentheses, x.(name)
fn memberName(x: Ast) Ast {
    if (x == .call and x.call.len == 2 and isId(x.call[0], "[]")) return x.call[1];
    return x;
}

pub fn apply(self: *State, i: usize, b: B, vs: []const Val) Error!void {
    const f = self.fr(i);
    const at = srcOf(f.node);
    const cx = f.cx;
    switch (b) {
        inline .void, .bool, .type, .ast, .inlineast, .any, .int, .schar, .sshort, .sint, .slong, .slonglong, .uchar, .ushort, .uint, .ulong, .ulonglong, .Fn => |tb| {
            try want(self, vs, 0, b, at);
            return self.finish(i, try self.typeVal(self.mk(@field(TypeIdx, @tagName(tb)))));
        },
        .arr => {
            try want(self, vs, 2, b, at);
            return self.finish(i, try self.typeVal(try self.arrOf(try self.usizeOf(vs[0], at), try self.typeOf(vs[1], at))));
        },
        .ptr => {
            try want(self, vs, 1, b, at);
            return self.finish(i, try self.typeVal(try self.ptrTo(try self.typeOf(vs[0], at))));
        },
        .refT => {
            try want(self, vs, 1, b, at);
            var t = try self.typeOf(vs[0], at);
            if (t.decorators.@"&") return self.fail(at, "a reference can't be to a reference", .{});
            t.decorators.@"&" = true;
            return self.finish(i, try self.typeVal(t));
        },
        .fnptr => {
            const ts = try self.a.alloc(Type, vs.len);
            for (vs, 0..) |v, k| {
                ts[k] = try self.typeOf(v, at);
                try self.checkRuntime(ts[k], at);
            }
            return self.finish(i, try self.typeVal(try self.fnptrOf(ts[0 .. ts.len - 1], ts[ts.len - 1])));
        },
        .@"comptime" => {
            try want(self, vs, 1, b, at);
            var t = try self.typeOf(vs[0], at);
            if (self.entry(t)) |e| if (e == .fnptr) return self.fail(at, "a function pointer can't be compile time", .{});
            // what's only known while compiling already is as it was
            if (!self.isCt(t)) t.decorators.@"comptime" = true;
            return self.finish(i, try self.typeVal(t));
        },
        .@"const", .@"volatile", .restrict => {
            try want(self, vs, 1, b, at);
            const t = try self.typeOf(vs[0], at);
            const lv = try self.a.dupe(Decor, self.levels(t));
            switch (b) {
                .@"const" => lv[0].@"const" = true,
                .@"volatile" => lv[0].@"volatile" = true,
                else => {
                    if (lv.len < 2) return self.fail(at, "only a pointer can be restrict", .{});
                    lv[0].@"*" = .restrict;
                },
            }
            return self.finish(i, try self.typeVal(try self.withLevels(t, lv)));
        },
        .this => {
            var it: ?*Scope = f.scope;
            while (it) |s| : (it = s.parent) if (s.this) |t| return self.finish(i, try self.typeVal(self.mk(t)));
            return self.fail(at, "@this() is only in a struct's block", .{});
        },
        .opaqueType => {
            try want(self, vs, 1, b, at);
            const name = try self.a.dupe(u8, try self.strOf(vs[0], at));
            return self.finish(i, try self.typeVal(self.mk(try self.intern(.{ .@"opaque" = name }))));
        },
        .returntype => {
            var it: ?*Scope = f.scope;
            while (it) |s| : (it = s.parent) if (s.ret) |t| return self.finish(i, try self.typeVal(t));
            return self.fail(at, "@returntype() is only in a function", .{});
        },
        .repeat => {
            if (vs.len > 1) return self.fail(at, "@repeat takes at most a loop", .{});
            if (cx) |ver| {
                if (ver.loops == 0) return self.fail(at, "@repeat isn't in a loop", .{});
                const target: usize = if (vs.len == 1) try self.usizeOf(vs[0], at) else ver.loops;
                if (target == 0 or target > ver.loops) return self.fail(at, "@repeat names a loop it isn't in", .{});
                const out: u32 = @intCast(ver.loops - target);
                // the blocks left on the way to that loop: their defers are
                // lowered here, innermost first, before the jump. what they
                // see of the block's value is nothing (void), as an unwind
                var left: List(struct { st: *lower.BlockSt, scope: *Scope }) = .empty;
                var passed: u32 = 0;
                var k = i;
                while (k > 0 and passed <= out) {
                    k -= 1;
                    const g = self.fr(k);
                    if (g.cx != ver) continue;
                    if (g.tag == .loop) passed += 1;
                    if (g.tag == .block) {
                        const n = if (g.p.blk.in_defers) g.p.blk.di else g.p.blk.defers.items.len;
                        if (n != 0) try left.append(self.a, .{ .st = g.p.blk, .scope = g.scope });
                    }
                }
                if (left.items.len == 0) {
                    try self.emit(ver, .{ .repeat = out });
                    return self.finish(i, try self.voidVal());
                }
                const nothing = try self.voidVal();
                // this frame runs the outermost one's and then jumps; the
                // others go on top of it, the innermost last, to run first
                var j = left.items.len;
                while (j > 0) {
                    j -= 1;
                    const lb = left.items[j];
                    const n = if (lb.st.in_defers) lb.st.di else lb.st.defers.items.len;
                    var defers: List(Ast) = .empty;
                    try defers.appendSlice(self.a, lb.st.defers.items[0..n]);
                    const st = try self.new(lower.BlockSt, .{
                        .items = &.{},
                        .defers = defers,
                        .di = n,
                        .in_defers = true,
                        .yielded = nothing,
                        .repeat = if (j == left.items.len - 1) out else null,
                    });
                    if (j == left.items.len - 1) {
                        self.become(i, .block, .{ .blk = st });
                        const fi = self.fr(i);
                        fi.scope = lb.scope;
                        fi.step = 2;
                    } else {
                        try self.push(.{ .tag = .block, .node = self.fr(i).node, .scope = lb.scope, .cx = ver, .step = 2, .base = 0, .p = .{ .blk = st } });
                    }
                }
                return;
            }
            var serial: u32 = 0;
            if (vs.len == 1) serial = @intCast(try self.usizeOf(vs[0], at)) else {
                var k = i;
                while (k > 0) {
                    k -= 1;
                    const g = self.fr(k);
                    if (g.tag == .loop and g.cx == null) {
                        serial = g.p.loop.serial;
                        break;
                    }
                }
                if (serial == 0) return self.fail(at, "@repeat isn't in a loop", .{});
            }
            self.unwind = serial;
            self.vals.items.len = f.base;
            self.frames.items.len = i;
        },
        .final => {
            try want(self, vs, 1, b, at);
            const ver = cx orelse return self.fail(at, "@final is for runtime code: while compiling, its value isn't there yet", .{});
            const v = vs[0];
            if (!known(v)) return self.fail(at, "@final takes what's known while compiling: a runtime value is already read when it runs", .{});
            const rt = try self.rtType(deref(v.T));
            try self.checkRuntime(rt, at);
            const n = try self.size(rt);
            const d = try self.newReg(ver, rt);
            if (n != 0) {
                // a place for it in rom, filled once compiling is done
                const z = try self.a.alloc(u8, n);
                @memset(z, 0);
                const off = try self.romOf(z);
                try self.finals.append(self.a, .{ .off = off, .mem = v.loc.mem, .t = rt, .at = at });
                try self.emit(ver, .{ .rom = .{ .d = d, .off = off } });
            }
            return self.finish(i, regVal(ver, d, rt, false));
        },
        .unfold => return self.finish(i, if (vs.len == 0) try self.voidVal() else vs[vs.len - 1]),
        .where => {
            try want(self, vs, 1, b, at);
            return self.finish(i, try ops.where(self, cx, vs[0], f.scope.kind == .structure, at));
        },
        .at => {
            try want(self, vs, 1, b, at);
            return self.finish(i, try ops.atPtr(self, cx, vs[0], at));
        },
        .alloca, .alloc => {
            try want(self, vs, 1, b, at);
            const t = try self.typeOf(vs[0], at);
            if (b == .alloca and cx != null and !self.isCt(t) and f.scope.kind != .structure) {
                const z = try self.newKnown(t);
                return self.finish(i, try ops.where(self, cx, z, false, at));
            }
            const z = try self.newKnown(t);
            return self.finish(i, try self.of(try self.ptrTo(t), usize, @intFromPtr(z.loc.mem)));
        },
        .free => return self.finish(i, try self.voidVal()),
        .zero => {
            try want(self, vs, 1, b, at);
            return self.finish(i, try self.newKnown(try self.typeOf(vs[0], at)));
        },
        .len => {
            try want(self, vs, 1, b, at);
            const t = deref(vs[0].T);
            if (t.raw == .ast or t.raw == .inlineast) {
                const x = try self.astOf(vs[0], at);
                return self.finish(i, try self.intOf(if (x == .call) x.call.len else 0));
            }
            if (t.raw == .type) {
                const tt = try self.typeOf(vs[0], at);
                if (self.entry(tt)) |e| switch (e) {
                    .arr => |x| return self.finish(i, try self.intOf(x.len)),
                    .@"struct" => |ms| return self.finish(i, try self.intOf(ms.len)),
                    .fnptr => |ts| return self.finish(i, try self.intOf(ts.len)),
                    else => {},
                };
            }
            if (self.entry(t)) |e| if (e == .arr) return self.finish(i, try self.intOf(e.arr.len));
            return self.fail(at, "a {f} has no length", .{fmt.fmtT(self, t)});
        },
        .get => {
            if (vs.len == 3) {
                // @get[ast, i, j]: items i up to j, as a call
                const x = try self.astOf(vs[0], at);
                const items: []const Ast = if (x == .call) x.call else &.{};
                const lo = @min(try self.usizeOf(vs[1], at), items.len);
                const hi = @min(@max(lo, try self.usizeOf(vs[2], at)), items.len);
                return self.finish(i, try self.astVal(.{ .call = items[lo..hi] }));
            }
            try want(self, vs, 2, b, at);
            return self.finish(i, try ops.get(self, cx, vs[0], vs[1], at));
        },
        .ast_stringeq => {
            try want(self, vs, 2, b, at);
            const x = try self.astOf(vs[0], at);
            const s = try self.strOf(vs[1], at);
            return self.finish(i, try self.boolVal(std.mem.eql(u8, try self.astText(x), s)));
        },
        .ast_string => {
            try want(self, vs, 1, b, at);
            return self.finish(i, try self.strVal(try self.astText(try self.astOf(vs[0], at))));
        },
        .apply => {
            try want(self, vs, 2, b, at);
            const x = try self.astOf(vs[1], at);
            if (x != .call) return self.fail(at, "@apply's list is a call", .{});
            const st = try self.new(ApplySt, .{ .f = vs[0], .items = x.call });
            try st.out.append(self.a, x.call[0]);
            self.vals.items.len = f.base;
            self.become(i, .apply, .{ .apply = st });
        },
        .gensym => {
            try want(self, vs, 1, b, at);
            const x = try self.astOf(vs[0], at);
            self.serial += 1;
            const base = if (x == .id) x.id.gets() else "g";
            return self.finish(i, try self.astVal(try self.synth(.id, try std.fmt.allocPrint(self.a, "{s}_{d}", .{ base, self.serial }))));
        },
        .id => {
            try want(self, vs, 1, b, at);
            return self.finish(i, try self.astVal(try self.synth(.id, try self.a.dupe(u8, try self.strOf(vs[0], at)))));
        },
        .compileerror => {
            try want(self, vs, 1, b, at);
            return self.fail(at, "{s}", .{try self.strOf(vs[0], at)});
        },
        .log => {
            for (vs) |v| std.debug.print("{f}\n", .{fmt.fmtV(self, v)});
            return self.finish(i, try self.voidVal());
        },
        .sizeof, .alignof => {
            try want(self, vs, 1, b, at);
            const t = if (deref(vs[0].T).raw == .type) try self.typeOf(vs[0], at) else deref(vs[0].T);
            const l = try self.layout(t);
            return self.finish(i, try self.intOf(if (b == .sizeof) l.size else l.alignment));
        },
        .offsetof => {
            try want(self, vs, 2, b, at);
            const t = try self.typeOf(vs[0], at);
            const x = try self.astOf(vs[1], at);
            const m = (try self.member(t, if (x == .id) x.id.gets() else "")) orelse return self.fail(at, "{f} has no member {f}", .{ fmt.fmtT(self, t), x });
            return self.finish(i, try self.intOf(m.off));
        },
        .membertype => {
            try want(self, vs, 1, b, at);
            const t = try self.typeOf(vs[0], at);
            if (self.isPtr(t)) return self.finish(i, try self.typeVal(try self.pointee(t)));
            if (self.entry(t)) |e| if (e == .arr) return self.finish(i, try self.typeVal(e.arr.elem));
            return self.fail(at, "a {f} has no member type", .{fmt.fmtT(self, t)});
        },
        .fieldname, .fieldtype, .fieldval => {
            try want(self, vs, 2, b, at);
            const isType = deref(vs[0].T).raw == .type;
            const t = if (isType) try self.typeOf(vs[0], at) else deref(vs[0].T);
            const k = try self.usizeOf(vs[1], at);
            if (self.entry(t)) |e| if (e == .fnptr and b == .fieldtype) {
                if (k >= e.fnptr.len) return self.fail(at, "{f} has no member {d}", .{ fmt.fmtT(self, t), k });
                return self.finish(i, try self.typeVal(e.fnptr[k]));
            };
            const m = (try self.memberAt(t, k)) orelse return self.fail(at, "{f} has no member {d}", .{ fmt.fmtT(self, t), k });
            switch (b) {
                .fieldname => return self.finish(i, try self.strVal(m.m.name)),
                .fieldtype => return self.finish(i, try self.typeVal(m.T)),
                else => return self.finish(i, try ops.memberOf(self, cx, if (isType) null else vs[0], t, m, at)),
            }
        },
        .isptr, .isarray, .isstruct, .isfnptr, .isreferance, .isconst, .isvolatile, .isrestrict, .iscomptime => {
            try want(self, vs, 1, b, at);
            const t = try self.typeOf(vs[0], at);
            const lv = self.levels(t);
            const r = switch (b) {
                .isptr => lv.len > 1,
                .isarray => self.isArrT(t),
                .isstruct => self.isStructT(t),
                .isfnptr => if (self.entry(t)) |e| e == .fnptr else false,
                .isreferance => t.decorators.@"&",
                .isconst => lv[0].@"const",
                .isvolatile => lv[0].@"volatile",
                .isrestrict => lv[0].@"*" == .restrict,
                else => self.isCt(t),
            };
            return self.finish(i, try self.boolVal(r));
        },
        .whereargs => {
            try want(self, vs, 1, b, at);
            const t = try self.typeOf(vs[0], at);
            const id = self.wherefrom.get(t.raw) orelse return self.fail(at, "{f} didn't come from a cached function", .{fmt.fmtT(self, t)});
            if (self.whereargs.get(t.raw)) |made| return self.finish(i, try self.typeVal(self.mk(made)));
            const func = self.functions.items[id];
            // the cached call that gave t
            var it = func.cache.valueIterator();
            const hit = while (it.next()) |c| {
                if (deref(c.val.T).raw == .type and !self.isPtr(c.val.T) and teq(rd(Type, c.val).*, t)) break c;
            } else return self.fail(at, "{f} isn't what its function gave", .{fmt.fmtT(self, t)});
            const ms = try self.a.alloc(types.TypeMap.StructMember, hit.args.len);
            for (func.params, hit.args, ms) |p, a, *m| {
                const at_ = deref(a.T);
                m.* = .{ .type = at_, .value = a.loc.mem, .name = p.call[1].id.gets(), .field = false };
            }
            const idx = try self.types.add(self.a, &self.decors, .{ .@"struct" = ms });
            try self.whereargs.put(self.a, t.raw, idx);
            return self.finish(i, try self.typeVal(self.mk(idx)));
        },
        .wherefrom => {
            try want(self, vs, 1, b, at);
            const t = try self.typeOf(vs[0], at);
            const id = self.wherefrom.get(t.raw) orelse return self.fail(at, "{f} didn't come from a cached function", .{fmt.fmtT(self, t)});
            return self.finish(i, try self.fnVal(id));
        },
        .path => {
            try want(self, vs, 1, b, at);
            const rel = try self.strOf(vs[0], at);
            return self.finish(i, try self.strVal(try resolvePath(self, f.scope.dir, rel)));
        },
        .import => {
            try want(self, vs, 1, b, at);
            const p = try self.a.dupe(u8, try self.strOf(vs[0], at));
            if (self.files.get(p)) |e| switch (e) {
                .busy => return self.fail(at, "{s} imports itself", .{p}),
                .done => |v| return self.finish(i, v),
            };
            const items = try self.parseFile(p, at);
            try self.files.put(self.a, p, .busy);
            self.vals.items.len = f.base;
            f.scope = try self.newScope(self.root, .file, std.fs.path.dirname(p) orelse ".");
            f.cx = null;
            self.become(i, .file, .{ .file = try self.new(FileSt, .{ .path = p, .items = items }) });
        },
        .using => {
            try want(self, vs, 1, b, at);
            if (deref(vs[0].T).raw == .type and !self.isPtr(vs[0].T)) {
                const t = try self.typeOf(vs[0], at);
                if (!self.isStructT(t)) return self.fail(at, "@using takes a struct, not a {f}", .{fmt.fmtT(self, t)});
                // fields are x()'s: made here when x makes them at runtime
                if (self.rt_structs.get(t.raw)) |src| if (!self.building.contains(t.raw)) {
                    const sc = try self.child(src.scope, .structure);
                    sc.this = t.raw;
                    const into = f.scope;
                    f.scope = sc;
                    self.vals.items.len = f.base;
                    self.become(i, .strct, .{ .strct = try self.new(lower.StructSt, .{ .idx = t.raw, .items = src.items, .construct = true, .using_into = into }) });
                    return;
                };
                try ops.using(self, f.scope, cx, try ops.construct(self, t, at), at);
                return self.finish(i, try self.voidVal());
            }
            try ops.using(self, f.scope, cx, vs[0], at);
            return self.finish(i, try self.voidVal());
        },
        .bind => {
            try want(self, vs, 2, b, at);
            const x = try self.astOf(vs[0], at);
            if (x != .id) return self.fail(at, "@bind's name is a name, not {f}", .{x});
            try self.bind(f.scope, x.id.gets(), vs[1], at);
            // a declaration is the value it names: @if[@bind[a, c], a, ...]
            return self.finish(i, vs[1]);
        },
        .unbind => {
            try want(self, vs, 1, b, at);
            const x = try self.astOf(vs[0], at);
            if (x != .id) return self.fail(at, "@unbind takes a name", .{});
            const v = find(f.scope, x.id.gets());
            if (v == null or v.? == null) return self.fail(at, "`{s}` isn't bound", .{x.id.gets()});
            self.seq += 1;
            try f.scope.hidden.put(self.a, x.id.gets(), .{ .seq = self.seq, .val = v.?.? });
            try f.scope.names.put(self.a, x.id.gets(), null);
            return self.finish(i, try self.voidVal());
        },
        .cinclude => {
            try want(self, vs, 1, b, at);
            var it: ?*Scope = f.scope;
            while (it) |s| : (it = s.parent) if (s.kind == .func) return self.fail(at, "@cinclude is only allowed at the top level", .{});
            try self.includes.append(self.a, try self.a.dupe(u8, try self.strOf(vs[0], at)));
            return self.finish(i, try self.voidVal());
        },
        .cexpr => {
            try want(self, vs, 2, b, at);
            const t = try self.typeOf(vs[0], at);
            const text = try self.a.dupe(u8, try self.strOf(vs[1], at));
            const ver = cx orelse return self.fail(at, "@cexpr can't run at compile time", .{});
            if (t.raw != .void) try self.checkRuntime(t, at);
            const d = try self.newReg(ver, t);
            try self.emit(ver, .{ .c = .{ .d = d, .sring = .{ .len = text.len, .ptr = text.ptr } } });
            return self.finish(i, if (t.raw == .void and !self.isPtr(t)) try self.voidVal() else regVal(ver, d, t, false));
        },
        .regname => {
            try want(self, vs, 1, b, at);
            const r = try self.materialize(cx, vs[0], at);
            return self.finish(i, try self.strVal(try std.fmt.allocPrint(self.a, "r{d}", .{r})));
        },
        .c => {
            try want(self, vs, 0, b, at);
            return self.finish(i, try ops.cNameVal(self, ""));
        },
        .@"." => {
            try want(self, vs, 2, b, at);
            const x = memberName(try self.astOf(vs[1], at));
            if (x != .id) return self.fail(at, "expected a member name, got {f}", .{x});
            return self.finish(i, try ops.dot(self, cx, vs[0], x.id.gets(), at));
        },
        .@":" => {
            try want(self, vs, 2, b, at);
            const x = memberName(try self.astOf(vs[1], at));
            if (x != .id) return self.fail(at, "expected a member name, got {f}", .{x});
            const t = deref(vs[0].T);
            const m = (try self.member(t, x.id.gets())) orelse return self.fail(at, "{f} has no member {s}", .{ fmt.fmtT(self, t), x.id.gets() });
            return self.finish(i, try ops.memberOf(self, cx, null, t, m, at));
        },
        .as => {
            try want(self, vs, 2, b, at);
            if (deref(vs[0].T).raw == .builtin and rd(B, vs[0]).* == .c) {
                const name = ops.cName(vs[0]);
                const t = try self.typeOf(vs[1], at);
                return self.finish(i, try ops.cVariable(self, cx, name, t, at));
            }
            const T = try self.typeOf(vs[1], at);
            if (deref(vs[0].T).raw == .Fn and !self.isPtr(vs[0].T)) if (self.entry(T)) |e| if (e == .fnptr) {
                if (cx == null) return self.fail(at, "a function pointer only exists at runtime", .{});
                return call.startSigCall(self, i, self.functions.items[rd(u32, vs[0]).*], T);
            };
            return self.finish(i, try ops.convert(self, cx, vs[0], T, at));
        },
        .@"=" => {
            try want(self, vs, 2, b, at);
            return self.finish(i, try ops.assign(self, cx, vs[0], vs[1], at));
        },
        .@"+", .@"-", .@"*", .@"/", .@"%", .@"==", .@"!=", .@"<", .@">", .@"<=", .@">=", .@"<=>", .@"and", .@"or", .xor, .band, .bor, .bxor, .shl, .shr => {
            try want(self, vs, 2, b, at);
            return self.finish(i, try ops.binop(self, cx, b, vs[0], vs[1], at));
        },
        else => return self.fail(at, "@{s} can't be used this way", .{@tagName(b)}),
    }
}

pub fn resolvePath(self: *State, dir: []const u8, rel: []const u8) Error![]const u8 {
    // one file, one path: files are kept by it, so ./a/../b and b are one import
    if (std.fs.path.isAbsolute(rel)) return std.fs.path.resolve(self.a, &.{rel});
    const p = try std.fs.path.resolve(self.a, &.{ dir, rel });
    if (std.Io.Dir.cwd().access(self.io, p, .{})) |_| return p else |_| {}
    // a path from where the compiler runs, as a root file's own are
    if (std.Io.Dir.cwd().access(self.io, rel, .{})) |_| return std.fs.path.resolve(self.a, &.{rel}) else |_| {}
    return p;
}
