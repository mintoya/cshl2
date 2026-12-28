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

fn signatureVersion(self: *State, func: *Function, sig: Type) Error!*Version {
    const holder = try self.newVersion(null, &.{}, self.mk(.void));
    try self.push(.{ .tag = .eval, .node = .{ .call = &.{} }, .scope = self.root, .cx = holder, .base = 0 });
    const depth = self.frames.items.len - 1;
    try call.startSigCall(self, depth, func, sig);
    try self.run(depth);
    _ = self.pop();
    const last = holder.ir.items[holder.ir.items.len - 1];
    return self.versions.items[last.node.@"fn".fnid];
}

pub fn apply(self: *State, i: usize, b: B, vs: []const Val) Error!void {
    const f = self.fr(i);
    const at = srcOf(f.node);
    const cx = f.cx;
    switch (b) {
        inline .void, .bool, .type, .ast, .inlineast, .any, .int, .schar, .sshort, .sint, .slong, .slonglong, .uchar, .ushort, .uint, .ulong, .ulonglong, .float, .lfloat, .Fn => |tb| {
            try want(self, vs, 0, b, at);
            return self.finish(i, try self.typeVal(self.mk(@field(TypeIdx, @tagName(tb)))));
        },
        .arr => {
            try want(self, vs, 2, b, at);
            return self.finish(i, try self.typeVal(try self.arrOf(try self.usizeOf(cx, vs[0], at), try self.typeOf(vs[1], at))));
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
        .@"var" => {
            try want(self, vs, 1, b, at);
            var t = try self.typeOf(vs[0], at);
            if (t.decorators.rest) return self.fail(at, "a @var() can't be of a @var()", .{});
            if (deref(t).raw != .ast or self.isPtr(t)) return self.fail(at, "a @var() takes its arguments as asts, not as a {f}", .{fmt.fmtT(self, t)});
            t.decorators.rest = true;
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
            // what's only known while compiling already is as it was; @any()
            // is marked all the same, as a result type it says the function
            // runs while compiling rather than being worked out from its body
            if (!self.isCt(t) or (t.raw == .any and !self.isPtr(t))) t.decorators.@"comptime" = true;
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
        .unqualified => {
            try want(self, vs, 1, b, at);
            return self.finish(i, try self.typeVal(try self.unq(try self.typeOf(vs[0], at))));
        },
        .this => {
            var it: ?*Scope = f.scope;
            while (it) |s| : (it = s.parent) if (s.this) |t| return self.finish(i, try self.typeVal(self.mk(t)));
            return self.fail(at, "@this() is only in a struct's block", .{});
        },
        .opaqueType => {
            try want(self, vs, 1, b, at);
            const name = try self.a.dupe(u8, try self.strOf(cx, vs[0], at));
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
                const loops = ver.body().loops;
                if (loops == 0) return self.fail(at, "@repeat isn't in a loop", .{});
                const target: usize = if (vs.len == 1) try self.usizeOf(cx, vs[0], at) else loops;
                if (target == 0 or target > loops) return self.fail(at, "@repeat names a loop it isn't in", .{});
                const out: u32 = @intCast(loops - target);
                // the blocks left on the way to that loop: their defers are
                // lowered here, innermost first, before the jump. what they
                // see of the block's value is nothing (void), as an unwind
                var left: List(struct { st: *lower.BlockSt, scope: *Scope }) = .empty;
                var passed: u32 = 0;
                var k = i;
                while (k > 0 and passed <= out) {
                    k -= 1;
                    const g = self.fr(k);
                    if (g.cx == null or g.cx.?.body() != ver.body()) continue;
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
            if (vs.len == 1) serial = @intCast(try self.usizeOf(cx, vs[0], at)) else {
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
        .unfold => return self.finish(i, if (vs.len == 0) try self.voidVal() else vs[vs.len - 1]),
        .where => {
            try want(self, vs, 1, b, at);
            return self.finish(i, try ops.where(self, cx, vs[0], f.scope.kind == .structure, at));
        },
        .at => {
            try want(self, vs, 1, b, at);
            return self.finish(i, try ops.atPtr(self, cx, vs[0], at));
        },
        .alloc => {
            try want(self, vs, 1, b, at);
            const t = try self.typeOf(vs[0], at);
            const z = try self.newMem(t);
            return self.finish(i, try self.of(try self.ptrTo(t), usize, @intFromPtr(z.loc.mem)));
        },
        .free => return self.finish(i, try self.voidVal()),
        .zero => {
            try want(self, vs, 1, b, at);
            return self.finish(i, try self.newMem(try self.typeOf(vs[0], at)));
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
                    .coroutine => {},
                    .@"opaque" => return self.finish(i, try self.intOf(try self.cinfo.memberCount(self, tt))),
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
                const lo = @min(try self.usizeOf(cx, vs[1], at), items.len);
                const hi = @min(@max(lo, try self.usizeOf(cx, vs[2], at)), items.len);
                return self.finish(i, try self.astVal(.{ .call = items[lo..hi] }));
            }
            try want(self, vs, 2, b, at);
            return self.finish(i, try ops.get(self, cx, vs[0], vs[1], at));
        },
        .ast_stringeq => {
            try want(self, vs, 2, b, at);
            const x = try self.astOf(vs[0], at);
            const s = try self.strOf(cx, vs[1], at);
            return self.finish(i, try self.ctBoolVal(std.mem.eql(u8, try self.astText(x), s)));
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
            return self.finish(i, try self.astVal(try self.synth(.id, try self.a.dupe(u8, try self.strOf(cx, vs[0], at)))));
        },
        .compileerror => {
            try want(self, vs, 1, b, at);
            return self.fail(at, "{s}", .{try self.strOf(cx, vs[0], at)});
        },
        .log => {
            var text: std.Io.Writer.Allocating = .init(self.a);
            for (vs, 0..) |v, k| {
                if (k != 0) text.writer.writeByte('\n') catch return error.OutOfMemory;
                text.writer.print("{f}", .{fmt.fmtV(self, v)}) catch return error.OutOfMemory;
            }
            try self.logs.append(self.a, .{ .msg = text.written(), .at = at, .trace = self.trace(at) });
            if (self.print_logs) std.debug.print("{s}\n", .{text.written()});
            return self.finish(i, try self.voidVal());
        },
        .sizeof, .alignof => {
            try want(self, vs, 1, b, at);
            const t = if (deref(vs[0].T).raw == .type) try self.typeOf(vs[0], at) else vs[0].T;
            const l: types.Layout = if (b == .sizeof and t.decorators.@"&") .of(*anyopaque) else try self.layout(t);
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
            const k = try self.usizeOf(cx, vs[1], at);
            if (self.entry(t)) |e| if (e == .fnptr and b == .fieldtype) {
                if (k >= e.fnptr.len) return self.fail(at, "{f} has no member {d}", .{ fmt.fmtT(self, t), k });
                return self.finish(i, try self.typeVal(e.fnptr[k]));
            };
            const m = (try self.memberAt(t, k)) orelse return self.fail(at, "{f} has no member {d}", .{ fmt.fmtT(self, t), k });
            switch (b) {
                .fieldname => return self.finish(i, try self.strVal(m.m.name)),
                .fieldtype => return self.finish(i, try self.typeVal(m.T)),
                else => return self.finish(i, try ops.memberOf(self, cx, if (isType) null else vs[0], m, at)),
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
            return self.finish(i, try self.ctBoolVal(r));
        },
        .whereargs => {
            try want(self, vs, 1, b, at);
            const t = try self.typeOf(vs[0], at);
            const id = self.wherefrom.get(t.raw) orelse return self.fail(at, "{f} didn't come from a cached function", .{fmt.fmtT(self, t)});
            const func = self.functions.items[id];
            // the cached call that gave t
            var it = func.cache.valueIterator();
            const hit = while (it.next()) |c| {
                if (deref(c.val.T).raw == .type and !self.isPtr(c.val.T) and teq(rd(Type, c.val).*, t)) break c;
            } else return self.fail(at, "{f} isn't what its function gave", .{fmt.fmtT(self, t)});
            // per argument a pointer to its type and one to its value: C shapes only
            const voidp = try self.ptrTo(self.mk(.void));
            // it points into compile-time memory: it's compile time
            var rt = try self.arrOf(hit.args.len, try self.arrOf(2, voidp));
            rt.decorators.@"comptime" = true;
            const r = try self.newMem(rt);
            const slots: [*]align(1) usize = @ptrCast(r.loc.mem);
            for (hit.args, 0..) |a, k| {
                slots[2 * k] = @intFromPtr((try self.typeVal(deref(a.T))).loc.mem);
                slots[2 * k + 1] = @intFromPtr(a.loc.mem);
            }
            return self.finish(i, r);
        },
        .wherefrom => {
            try want(self, vs, 1, b, at);
            const t = try self.typeOf(vs[0], at);
            const id = self.wherefrom.get(t.raw) orelse return self.fail(at, "{f} didn't come from a cached function", .{fmt.fmtT(self, t)});
            return self.finish(i, try self.fnVal(id));
        },
        .path => {
            try want(self, vs, 1, b, at);
            const rel = try self.strOf(cx, vs[0], at);
            return self.finish(i, try self.strVal(try resolvePath(self, f.scope.dir, rel)));
        },
        .import => {
            try want(self, vs, 1, b, at);
            const p = try self.a.dupe(u8, try self.strOf(cx, vs[0], at));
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
        .c => {
            if (vs.len == 0) return self.fail(at, "@c takes a type, then its C in parts", .{});
            const t = try self.typeOf(vs[0], at);
            const is_type = t.raw == .type and !self.isPtr(t);
            // the parts in order, all C text: a value is in it as @regname(v)
            var text: std.ArrayList(u8) = .empty;
            for (vs[1..]) |v| try text.appendSlice(self.a, cText(self, v) orelse
                return self.fail(at, "@c's parts are C text, not a {f}: a value goes in as @regname(v)", .{fmt.fmtT(self, State.deref(v.T))}));
            if (is_type) {
                // nothing runs, so this is compile time too
                const ct = (try self.cinfo.lookup(self, text.items, at)) orelse return self.fail(at, "the @cincludes have no type `{s}`", .{text.items});
                return self.finish(i, try self.typeVal(ct));
            }
            if (self.isCt(t)) {
                // a compile-time int: C's integer constant expression, which
                // C knows before anything runs
                const ut = try self.unq(t);
                if (!self.isCInt(ut)) {
                    // anything else C has: its bytes, as C makes them
                    const bytes = try self.cinfo.valueBytes(self, ut, text.items, at);
                    const r = try self.newMem(t);
                    @memcpy(r.loc.mem[0..bytes.len], bytes);
                    return self.finish(i, r);
                }
                const x = (try self.cinfo.constant(self, text.items, at)) orelse
                    return self.fail(at, "`{s}` isn't an integer constant expression of the @cincludes", .{text.items});
                if (!State.fitsC(ut, x)) return self.fail(at, "{d} doesn't fit in a {f}", .{ x, fmt.fmtT(self, t) });
                const r = try self.newMem(t);
                State.writeC(ut, r.loc.mem, x);
                return self.finish(i, r);
            }
            const ver = cx orelse return self.fail(at, "@c is C: it only runs at runtime", .{});
            if (t.raw != .void) try self.checkRuntime(t, at);
            const d = try self.newReg(ver, t);
            ver.body().addresses.clobber();
            try self.emit(ver, .{ .c = .{ .d = d, .sring = .{ .len = text.items.len, .ptr = text.items.ptr } } });
            return self.finish(i, if (t.raw == .void and !self.isPtr(t)) try self.voidVal() else regVal(ver, d, t, false));
        },
        .running, .@"resume" => {
            try want(self, vs, 1, b, at);
            const instance = vs[0];
            const t = deref(instance.T);
            const entry = self.entry(t);
            if (entry == null or entry.? != .coroutine)
                return self.fail(at, "@{s} expects a coroutine instance", .{@tagName(b)});
            const v = self.versions.items[entry.?.coroutine.version];
            if (b == .running) {
                const state = v.framed.?.fields[0];
                const pc = try self.subVal(cx, instance, state.off, state.T, at);
                return self.finish(i, try ops.binop(self, cx, .@"!=", pc, try self.intOf(1), at));
            }
            if (!instance.T.decorators.@"&" or self.isPtr(t) or self.levels(t)[0].@"const")
                return self.fail(at, "@resume takes a mutable coroutine instance", .{});
            const caller = cx orelse return self.fail(at, "@resume requires a runtime context", .{});
            const sig = v.framed.?.signature;
            const d = try self.newReg(caller, sig);
            try self.emit(caller, .{ .@"fn" = .{ .fnid = v.id, .d = d } });
            return self.callFnptr(i, regVal(caller, d, sig, false), &.{instance}, at);
        },
        .@"suspend" => {
            if (cx == null or !cx.?.body().coroutine)
                return self.fail(at, "@suspend is only available in a coroutine step", .{});
            const ver = cx.?.body();
            const empty = if (ver.given) |t| self.plainIs(t, .void) else vs.len == 0;
            try want(self, vs, if (empty) 0 else 1, b, at);
            const r: Reg = if (empty) cir.Reg_term else blk: {
                if (ver.given) |t| break :blk try self.materialize(cx, try ops.convert(self, cx, vs[0], t, at), at);
                if (self.plainIs(try self.unq(vs[0].T), .void)) return self.fail(at, "use @suspend() for a void yield", .{});
                if (vs[0].T.raw != .int) break :blk try self.materialize(cx, vs[0], at);
                // Until the result type is known, the offset indexes literals.
                const d = try self.newReg(ver, self.mk(.int));
                const off = ver.suspend_literals.items.len;
                try ver.suspend_literals.append(self.a, try ops.value(self, null, vs[0], at));
                try self.emit(ver, .{ .rom = .{ .d = d, .off = off } });
                break :blk d;
            };
            try self.emit(ver, .{ .@"suspend" = r });
            return self.finish(i, try self.voidVal());
        },
        .regname => {
            try want(self, vs, 1, b, at);
            if (vs[0].loc != .reg) return self.fail(at, "@regname takes a runtime value: a compile-time one has no register", .{});
            try self.use(cx, vs[0], at);
            const space = &cx.?.body().addresses;
            try space.invalidate(self.a, vs[0].loc.reg.r);
            try self.emit(cx.?, .{ .pin = vs[0].loc.reg.r });
            return self.finish(i, try self.strVal(try std.fmt.allocPrint(self.a, "r{d}", .{vs[0].loc.reg.r})));
        },
        .@"extern" => {
            if (vs.len < 3) return self.fail(at, "@extern takes a name, a function, its arguments' types and its result's: @extern[name, f, [args..], R]", .{});
            var it: ?*Scope = f.scope;
            while (it) |s| : (it = s.parent) if (s.kind == .func) return self.fail(at, "@extern is only allowed at the top level", .{});
            const name = try self.a.dupe(u8, try self.strOf(cx, vs[0], at));
            try checkCName(self, name, at);
            if (deref(vs[1].T).raw != .Fn or self.isPtr(vs[1].T)) return self.fail(at, "@extern's second is the function, not a {f}", .{fmt.fmtT(self, deref(vs[1].T))});
            const func = self.functions.items[rd(u32, vs[1]).*];
            const R = try self.typeOf(vs[vs.len - 1], at);
            if (!(R.raw == .void and !self.isPtr(R))) try self.checkRuntime(R, at);
            const ts = try self.a.alloc(Type, vs.len - 3);
            for (vs[2 .. vs.len - 1], ts) |v, *t| {
                t.* = try self.typeOf(v, at);
                try self.checkRuntime(t.*, at);
            }
            // F as a function of exactly this signature, as `as @fnptr` makes
            // it: its version, made in a function of its own that's never emitted
            const ver = try signatureVersion(self, func, try self.fnptrOf(ts, R));
            for (self.externs.items) |e| if (e.ver == ver) return self.fail(at, "this function, with these types, is already @extern `{s}`", .{e.name});
            try self.externs.append(self.a, .{ .name = name, .ver = ver });
            return self.finish(i, try self.voidVal());
        },
        .cinclude => {
            try want(self, vs, 1, b, at);
            var it: ?*Scope = f.scope;
            while (it) |s| : (it = s.parent) if (s.kind == .func) return self.fail(at, "@cinclude is only allowed at the top level", .{});
            try self.includes.append(self.a, try self.a.dupe(u8, try self.strOf(cx, vs[0], at)));
            return self.finish(i, try self.voidVal());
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
            return self.finish(i, try ops.memberOf(self, cx, null, m, at));
        },
        .as => {
            try want(self, vs, 2, b, at);
            const T = try self.typeOf(vs[1], at);
            if (deref(vs[0].T).raw == .Fn and !self.isPtr(vs[0].T)) if (self.entry(T)) |e| if (e == .fnptr) {
                if (cx == null) return self.fail(at, "a function pointer only exists at runtime", .{});
                return call.startSigCall(self, i, self.functions.items[rd(u32, vs[0]).*], T);
            };
            return self.finish(i, try ops.convert(self, cx, vs[0], T, at));
        },
        .@"=" => {
            try want(self, vs, 2, b, at);
            // only a reference is a place: any other value is only a value
            if (!vs[0].T.decorators.@"&")
                return self.fail(at, "a {f} isn't a reference: only a reference can be assigned (let makes one)", .{fmt.fmtT(self, deref(vs[0].T))});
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
    // relative to the file it's written in, wherever the compiler runs;
    // whole, so it names the file wherever it's used
    if (std.fs.path.isAbsolute(dir)) return std.fs.path.resolve(self.a, &.{ dir, rel });
    const cwd = std.process.currentPathAlloc(self.io, self.a) catch return self.fail(null, "can't tell where the compiler runs", .{});
    return std.fs.path.resolve(self.a, &.{ cwd, dir, rel });
}

/// v's text, when it's a compile-time string
/// an @extern's name: a C name, and not one the C output has already: its
/// own (main, cshl_..., a letter and a number) or another @extern's
fn checkCName(self: *State, name: []const u8, at: ?SrcRef) Error!void {
    const ok = name.len > 0 and !std.ascii.isDigit(name[0]) and for (name) |ch| {
        if (!std.ascii.isAlphanumeric(ch) and ch != '_') break false;
    } else true;
    if (!ok) return self.fail(at, "`{s}` isn't a C name", .{name});
    const generated = name.len > 1 and std.mem.indexOfScalar(u8, "ftraL", name[0]) != null and for (name[1..]) |ch| {
        if (!std.ascii.isDigit(ch)) break false;
    } else true;
    if (generated or std.mem.startsWith(u8, name, "cshl_"))
        return self.fail(at, "`{s}` is a name the C output gives its own", .{name});
    for (self.externs.items) |e| if (std.mem.eql(u8, e.name, name)) return self.fail(at, "`{s}` is already an @extern", .{name});
}

fn cText(self: *State, v: Val) ?[]const u8 {
    const t = State.deref(v.T);
    if (v.loc != .mem or self.isPtr(t)) return null;
    const e = self.entry(t) orelse return null;
    if (e != .arr or e.arr.elem.raw != .uchar or self.isPtr(e.arr.elem) or !self.isCt(t)) return null;
    return v.loc.mem[0..e.arr.len];
}
