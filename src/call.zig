//! Calls: binding parameters, then a macro, an inlined body, a cached
//! compile-time run, or a runtime version of the function, specialized on
//! its compile-time arguments and its runtime arguments' types.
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
const branch = @import("branch.zig");
const State = lower.State;
const Val = lower.Val;
const Version = lower.Version;
const Scope = lower.Scope;
const Function = lower.Function;
const Arg = lower.Arg;
const Error = lower.Error;
const ops = @import("ops.zig");
const regframe = @import("regframe.zig");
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
const teq = State.teq;
const builtinNamed = State.builtinNamed;
const Field = State.Field;
const CallSt = lower.CallSt;
const ApplySt = lower.ApplySt;
const QuoteSt = lower.QuoteSt;
const BargsSt = lower.BargsSt;
const FileSt = lower.FileSt;
const MethodSt = lower.MethodSt;

/// whether the call at i is part of an expression @typeof is looking at, and
/// not of a body that has to run for it (a macro's, a compile-time one's)

pub fn underTypeof(self: *State, i: usize) bool {
    var k = i;
    while (k > 0) {
        k -= 1;
        const g = self.fr(k);
        if (g.tag == .compiles and g.p.comp.typeof) return true;
        if (g.tag == .compiled and g.p.compiled.type_query) return true;
        // a body that has to run, or a signature being worked out
        if (g.tag == .call and !(g.step == 4 and g.p.call.mode == .inl)) return false;
        if (g.tag == .file or g.tag == .apply or g.tag == .quote) return false;
    }
    return false;
}

/// a parameter known while compiling: an @any() one by what it was given
fn ctParam(self: *State, pt: Type, v: Val) bool {
    if (pt.raw == .any) return self.isCt(v.T);
    return self.isCt(pt);
}
/// a parameter that isn't a C argument: compile time, or void
fn noArg(self: *State, pt: Type, v: Val) bool {
    const t = deref(v.T);
    return ctParam(self, pt, v) or (t.raw == .void and !self.isPtr(t));
}

pub fn startCall(self: *State, i: usize, func: *Function, args: []const Arg, outline: bool) Error!void {
    return beginCall(self, i, func, .{ .mixed = args }, outline);
}

pub fn startSyntaxCall(self: *State, i: usize, func: *Function, args: []const Ast, outline: bool) Error!void {
    return beginCall(self, i, func, .{ .syntax = args }, outline);
}

fn beginCall(self: *State, i: usize, func: *Function, args: CallSt.Args, outline: bool) Error!void {
    const f = self.fr(i);
    const prepared = if (func.branch_code != null and !outline and f.cx == null and
        args.len() == func.branch_code.?.params.len and self.probe == null and self.seen == null)
        func.branch_code
    else
        null;
    const callee = if (prepared != null) func.scope else try self.newScope(func.scope, .func, func.scope.dir);
    if (prepared == null) callee.seen = func.seq;
    const st = try self.new(CallSt, .{
        .func = func,
        .args = args,
        .callee = callee,
        .prepared = prepared,
        .caller = f.scope,
        .ccx = f.cx,
        .outline = outline,
    });
    self.vals.items.len = f.base;
    self.become(i, .call, .{ .call = st });
}

pub fn isBareAst(self: *State, t: Type) bool {
    return self.plainIs(t, .ast);
}

pub fn keyOf(self: *State, st: *CallSt) Error![]const u8 {
    var k: List(u8) = .empty;
    for (st.pvals.items, st.ptypes.items) |v, pt| {
        if (ctParam(self, pt, v)) {
            try keyVal(self, &k, v);
        } else {
            const t = if (pt.raw == .any) deref(v.T) else pt;
            try k.appendSlice(self.a, "t");
            try k.appendSlice(self.a, std.mem.asBytes(&t));
            try k.appendSlice(self.a, std.mem.asBytes(&pt.decorators));
        }
    }
    return k.items;
}

fn keyAst(self: *State, k: *List(u8), node: Ast) Error!void {
    const a = self.a;
    try k.append(a, @intFromEnum(node));
    switch (node) {
        .nil => {},
        .id => |r| {
            try k.appendSlice(a, std.mem.asBytes(&r.len));
            try k.appendSlice(a, r.gets());
        },
        .val => |v| if (v.ty.decorators.@"&") {
            // A reference binds the specialization to storage, even if its contents change.
            try k.appendSlice(a, std.mem.asBytes(&v.ty));
            try k.appendSlice(a, std.mem.asBytes(&v.data));
        } else try keyVal(self, k, v.value()),
        .call => |items| {
            try k.appendSlice(a, std.mem.asBytes(&items.len));
            for (items) |item| try keyAst(self, k, item);
        },
    }
}

pub fn keyVal(self: *State, k: *List(u8), v: Val) Error!void {
    const t = deref(v.T);
    try k.appendSlice(self.a, std.mem.asBytes(&t));
    // compile-time parameters, or a call that runs while compiling: bytes
    std.debug.assert(v.loc == .mem);
    if (self.isPtr(t)) {
        try k.appendSlice(self.a, v.loc.mem[0..@sizeOf(usize)]);
    } else switch (t.raw) {
        .int => {
            var w: std.Io.Writer.Allocating = .init(self.a);
            State.rdInt(v).format(&w.writer) catch return error.OutOfMemory;
            try k.appendSlice(self.a, w.written());
        },
        .ast, .inlineast => try keyAst(self, k, rd(Ast, v).*),
        else => try k.appendSlice(self.a, v.loc.mem[0..try self.size(t)]),
    }
    try k.append(self.a, 0);
}

// An indirect callee or a parameter accepting syntax can require a
// different specialization. Preserve arguments that already ran.
fn restoreScope(self: *State, st: *CallSt, program: *const branch.Program, at: ?SrcRef) Error!void {
    st.prepared = null;
    st.callee = try self.newScope(st.func.scope, .func, st.func.scope.dir);
    st.callee.seen = st.func.seq;
    for (st.pvals.items, 0..) |v, k| try self.bindId(st.callee, program.names[k], v, at);
}

pub fn stCall(self: *State, i: usize) Error!void {
    const f = self.fr(i);
    const st = f.p.call;
    const func = st.func;
    const at = srcOf(f.node);
    switch (f.step) {
        0 => {
            if (st.prepared) |program| {
                if (st.pi < program.params.len) {
                    const plan = program.params[st.pi];
                    if (plan == .expression) {
                        f.step = 1;
                        return plan.start(self, st);
                    }
                    const arg = st.args.get(st.pi);
                    if (arg == .val) return argParam(self, i, st, program.names[st.pi], plan.fixed, arg.val, at);
                    try st.ptypes.append(self.a, plan.fixed);
                    f.step = 2;
                    if (st.lowered_args) return branch.pushArgument(self, i, arg.ast);
                    const slot = if (st.args == .syntax) f.argSlot(st.args.syntax, st.pi) else null;
                    return self.pushSlot(arg.ast, st.caller, null, slot);
                }
                if (!program.accepts(self, st.pvals.items)) {
                    try restoreScope(self, st, program, at);
                    return;
                }
                f.step = 3;
                if (program.result == .expression) return program.result.start(self, st);
                st.R = program.result.fixed;
                return;
            }
            if (st.declaring) {
                if (st.pi < func.params.len) {
                    f.step = 1;
                    return self.pushEval(func.params[st.pi].call[2], st.callee, null);
                }
                const ver = st.ver.?;
                ver.args = try self.a.dupe(Type, ver.regs.items);
                st.mode = .ver;
                return self.startFunctionBody(i, st.callee, ver);
            }
            if (st.pi == func.params.len) {
                if (st.args.len() != func.params.len and st.rest == null and st.sig != null) return sigFail(self, st, at);
                if (st.args.len() != func.params.len and st.rest == null)
                    return self.fail(at, "this function takes {d} argument{s}, not {d}", .{ func.params.len, if (func.params.len == 1) "" else "s", st.args.len() });
                if (func.constructor) |sig| {
                    st.ver = sig.version;
                    st.R = sig.version.ret;
                    if (underTypeof(self, i)) return self.finish(i, try self.newMem(st.R));
                    if (st.ccx == null or self.isCt(st.R)) {
                        st.mode = .interp;
                        st.callee.ret = st.R;
                        return self.startFunctionBody(i, st.callee, null);
                    }
                    return emitCall(self, i);
                }
                f.step = 3;
                return self.pushEval(func.ret.?, st.callee, null);
            }
            // the last parameter can be a @var(), which takes none just as well
            const last = st.pi + 1 == func.params.len;
            if (st.pi >= st.args.len() and !last and st.sig != null) return sigFail(self, st, at);
            if (st.pi >= st.args.len() and !last)
                return self.fail(at, "this function takes {d} argument{s}, not {d}", .{ func.params.len, if (func.params.len == 1) "" else "s", st.args.len() });
            f.step = 1;
            if (func.constructor != null) return;
            return self.pushEval(func.params[st.pi].call[2], st.callee, null);
        },
        1 => {
            if (st.declaring) {
                const p = func.params[st.pi];
                const t = try self.typeOf(self.pop(), srcOf(p));
                if (t.decorators.rest or t.raw == .any or self.isCt(t) or (t.raw == .void and !self.isPtr(t)))
                    return self.failN(p, "a structure parameter must have a concrete runtime type", .{});
                func.constructor.?.params[st.pi] = t;
                const arg = try runtimeParam(self, st.ver.?, t, @intCast(st.pi));
                try self.bindId(st.callee, p.call[1].id, arg, srcOf(p));
                st.pi += 1;
                f.step = 0;
                return;
            }
            const pid = if (st.prepared) |p| p.names[st.pi] else func.params[st.pi].call[1].id;
            const T = if (func.constructor) |sig| sig.params[st.pi] else try self.typeOf(self.pop(), pid);
            if (st.prepared) |program| {
                if (T.decorators.rest or isBareAst(self, T)) try restoreScope(self, st, program, at);
            }
            if (T.decorators.rest) {
                if (st.pi + 1 != func.params.len) return self.fail(srcOf(func.params[st.pi]), "a @var() is a function's last parameter", .{});
                if (st.sig != null) return sigFail(self, st, at);
                var E = T;
                E.decorators.rest = false;
                st.rest = E;
                f.step = 7;
                return;
            }
            if (st.pi >= st.args.len()) {
                if (st.sig != null) return sigFail(self, st, at);
                return self.fail(at, "this function takes {d} argument{s}, not {d}", .{ func.params.len, if (func.params.len == 1) "" else "s", st.args.len() });
            }
            const arg = st.args.get(st.pi);
            if (isBareAst(self, T)) {
                if (st.lowered_args) branch.skipArgument(self, i);
                const v = switch (arg) {
                    .ast => |x| try self.astVal(x),
                    .val => |v| blk: {
                        _ = try self.astOf(v, at);
                        break :blk v;
                    },
                };
                try param(self, st, pid, T, v, at);
                f.step = 0;
                return;
            }
            switch (arg) {
                .val => |v| return argParam(self, i, st, pid, T, v, at),
                .ast => |x| {
                    try st.ptypes.append(self.a, T);
                    f.step = 2;
                    if (st.lowered_args) return branch.pushArgument(self, i, x);
                    const slot = if (st.args == .syntax) f.argSlot(st.args.syntax, st.pi) else null;
                    return self.pushSlot(x, st.caller, st.ccx, slot);
                },
            }
        },
        2 => {
            const v = self.pop();
            const T = st.ptypes.pop().?;
            const pid = if (st.prepared) |p| p.names[st.pi] else func.params[st.pi].call[1].id;
            return argParam(self, i, st, pid, T, v, srcOf(st.args.get(st.pi).ast));
        },
        // a @var(): each of the rest of the arguments, as its element type
        // takes it, then all of them as one [] ast
        7 => {
            const E = st.rest.?;
            const k = st.pi + st.rest_items.items.len;
            if (k == st.args.len()) {
                const items = try self.a.alloc(Ast, st.rest_items.items.len + 1);
                items[0] = try self.synth(.id, "[]");
                @memcpy(items[1..], st.rest_items.items);
                const pid = if (st.prepared) |p| p.names[st.pi] else func.params[st.pi].call[1].id;
                try param(self, st, pid, E, try self.astVal(.{ .call = items }), at);
                f.step = 0;
                return;
            }
            switch (st.args.get(k)) {
                .ast => |x| {
                    if (isBareAst(self, E)) {
                        if (st.lowered_args) branch.skipArgument(self, i);
                        return st.rest_items.append(self.a, x);
                    }
                    f.step = 8;
                    if (st.lowered_args) return branch.pushArgument(self, i, x);
                    const slot = if (st.args == .syntax) f.argSlot(st.args.syntax, k) else null;
                    return self.pushSlot(x, st.caller, st.ccx, slot);
                },
                .val => |v| try restItem(self, st, v, at),
            }
        },
        8 => {
            try restItem(self, st, self.pop(), srcOf(st.args.get(st.pi + st.rest_items.items.len).ast));
            f.step = 7;
        },
        // what the function's `as` made of an argument
        6 => {
            const v = self.pop();
            const T = st.ptypes.pop().?;
            const pid = if (st.prepared) |p| p.names[st.pi] else func.params[st.pi].call[1].id;
            try param(self, st, pid, T, try ops.convert(self, st.ccx, v, T, at), at);
            f.step = 0;
        },
        3 => {
            const R = if (st.prepared) |p| switch (p.result) {
                .fixed => st.R,
                .expression => try self.typeOf(self.pop(), p.site),
            } else try self.typeOf(self.pop(), srcOf(func.ret.?));
            if (st.prepared) |p| {
                if (self.plainIs(R, .inlineast)) try restoreScope(self, st, p, at);
            }
            st.R = R;
            if (st.prepared == null) st.callee.ret = R;
            if (func.coroutine) {
                if (st.program or st.sig != null)
                    return self.fail(at, "a coroutine constructor cannot serve as an ordinary function pointer or entry point", .{});
                if (R.decorators.@"&" or (self.isCt(R) and (R.raw != .any or self.levels(R)[0].@"comptime")))
                    return self.fail(at, "a coroutine needs a runtime result type or any", .{});
            }
            if (st.program) {
                if (self.isCt(R) or deref(R).raw == .any or self.plainIs(R, .inlineast)) return self.fail(at, "the program's function runs at runtime", .{});
                if (!teq(deref(R), self.mk(.sint))) return self.fail(at, "the program's function gives an @sint(), the exit code, not a {f}", .{fmt.fmtT(self, R)});
                const pts = st.ptypes.items[@intFromBool(self.main_self)..];
                if (pts.len == 2) {
                    const argc = pts[0];
                    const argv = pts[1];
                    if (!teq(try self.unq(argc), self.mk(.sint))) return self.fail(at, "the program's argc is an @sint()", .{});
                    const lv = self.levels(argv);
                    if (lv.len != 3 or argv.decorators.@"&" or (argv.raw != .schar and argv.raw != .uchar))
                        return self.fail(at, "the program's argv is a pointer to pointers to chars", .{});
                }
            }
            if (st.sig != null and (self.isCt(R) or deref(R).raw == .any or self.plainIs(R, .inlineast))) return sigFail(self, st, at);
            const ret_raw = deref(R).raw;
            if (self.plainIs(R, .inlineast)) {
                func.is_macro = true;
                st.mode = .macro;
                if (st.prepared == null) st.callee.ret = null;
                return self.startFunctionBody(i, st.callee, null);
            }
            if (st.outline) return self.fail(at, "@outlineast takes a macro call", .{});
            // an @any() result is its body's: in compile-time code, where
            // everything is known, the body runs; otherwise it's a function
            // like any other, whose result type is worked out by lowering it.
            // comptime(any) isn't inferred: it runs while compiling, as any
            // other compile-time result does
            const infer = ret_raw == .any and !self.isPtr(R) and !self.levels(R)[0].@"comptime";
            if (infer and !func.coroutine and st.ccx == null) {
                st.mode = .inl;
                if (st.prepared == null) st.callee.ret = null;
                return self.startFunctionBody(i, st.callee, null);
            }
            // in @typeof, a runtime function's type is its result type: it
            // doesn't run. a compile-time one runs, effects and all, as it would
            // anywhere: what it gives is what the rest is typed by
            if (!func.coroutine and !infer and st.sig == null and !st.program and underTypeof(self, i) and !self.isCt(R))
                return self.finish(i, try self.newMem(R));
            if (func.coroutine or infer) {} else if (self.isCt(R) or (ret_raw == .void and !self.isPtr(R) and st.ccx == null)) {
                st.mode = .ct;
                // from runtime code, what goes in has to be compile time as
                // it's given: whether a runtime value happens to be known
                // doesn't matter
                if (st.ccx != null) if (st.runtime_arg.get()) |ra|
                    return self.fail(ra, "this is a runtime value, and the function it's given to runs while compiling", .{});
                const vol = self.levels(R)[0].@"volatile" or (ret_raw == .void and !self.levels(R)[0].@"comptime");
                if (!vol) {
                    // the result type made it run while compiling, so every
                    // argument is known and the body reads it: each one is in
                    // the key, not only the ones typed compile time
                    var k: List(u8) = .empty;
                    for (st.pvals.items) |v| try keyVal(self, &k, v);
                    st.key = k.items;
                    if (func.cache.get(st.key)) |hit| {
                        if (self.prof) |p| p.ct_hits += 1;
                        return self.finish(i, hit.val);
                    }
                }
                st.made = self.types.entries.items.len;
                if (st.prepared == null) if (try self.engine.execute(self, st)) |result| {
                    // Finish through the ordinary compile-time result cache.
                    f.step = 4;
                    return self.vals.append(self.a, result);
                };
                return self.startFunctionBody(i, st.callee, null);
            }
            if (!func.coroutine and st.ccx == null) {
                if (st.prepared == null) if (try self.engine.execute(self, st)) |result| return self.finish(i, result);
                st.mode = .interp;
                return self.startFunctionBody(i, st.callee, null);
            }
            // a runtime function: this version of it, called
            if (!infer) try self.checkRuntime(R, at);
            if (st.sig) |sig| {
                const ts = self.entry(sig).?.fnptr;
                // a reference, in a parameter or the result, is one in both
                const tr = ts[ts.len - 1];
                if (R.decorators.@"&" != tr.decorators.@"&" or !teq(try self.unq(R), try self.unq(tr))) return sigFail(self, st, at);
                for (st.ptypes.items, ts[0 .. ts.len - 1]) |pt, t| if (self.isCt(pt) or pt.decorators.@"&" != t.decorators.@"&" or !teq(try self.unq(pt), try self.unq(t)))
                    return sigFail(self, st, at);
            }
            st.mode = .ver;
            st.key = try keyOf(self, st);
            // a @volatile(@any()) result is made each time, as a compile-time
            // call's is: it isn't the same function each time
            const fresh = infer and self.levels(R)[0].@"volatile";
            if (if (fresh) null else func.versions.get(st.key)) |ver| {
                st.ver = ver;
                if (infer) return callInferred(self, i, ver, R.decorators.@"&", at);
                if (st.sig != null) return emitFnptr(self, i);
                return emitCall(self, i);
            }
            var cargs: List(Type) = .empty;
            for (st.ptypes.items, st.pvals.items) |pt, v| {
                if (noArg(self, pt, v)) continue;
                const t = deref(v.T);
                if (pt.decorators.@"&") try cargs.append(self.a, try self.ptrTo(t)) else try cargs.append(self.a, t);
            }
            // an @any() result has a type of its own until the body gives the
            // real one, as a struct is @this() before its block is done: that's
            // @returntype() in the body, and what calls of it give meanwhile
            var RV = R;
            var ph: ?TypeIdx = null;
            if (infer) {
                const idx = try self.types.add(self.a, .{ .@"struct" = .{} });
                ph = idx;
                RV = self.mk(idx);
                RV.decorators.@"&" = R.decorators.@"&";
                st.R = RV;
            }
            // a reference result comes back as where it is
            const ver = try self.newVersion(func, cargs.items, if (RV.decorators.@"&") try self.ptrTo(deref(RV)) else RV);
            ver.coroutine = func.coroutine;
            if (ph) |idx| {
                ver.pending = idx;
                try self.pending.put(self.a, idx, ver);
            } else ver.given = R;
            if (!fresh) try func.versions.put(self.a, st.key, ver);
            st.ver = ver;
            const vs = try self.newScope(func.scope, .func, func.scope.dir);
            vs.seen = func.seq;
            vs.ret = RV;
            var argi: u8 = 0;
            for (func.params, st.ptypes.items, st.pvals.items) |p, pt, v| {
                const pid = p.call[1].id;
                if (noArg(self, pt, v)) {
                    try self.bindId(vs, pid, v, at);
                    continue;
                }
                var bt = deref(v.T);
                bt.decorators.@"&" = pt.decorators.@"&";
                try self.bindId(vs, pid, try runtimeParam(self, ver, bt, argi), at);
                argi += 1;
            }
            return self.startFunctionBody(i, vs, ver);
        },
        4 => {
            const last = self.pop();
            // The first evaluation has inlined stable syntax macros. Resolve
            // the resulting body once, after its caller-local bindings exist.
            if (func.resolved != null and !func.checked_body and func.branch_code == null and
                st.ccx == null and self.seen == null and self.probe == null and !self.building_ir and
                (st.mode == .ct or st.mode == .interp or st.mode == .inl))
            {
                func.checked_body = true;
                if (branch.prepare(self, st)) |program| {
                    func.branch_code = try self.new(branch.Program, program);
                } else |err| switch (err) {
                    error.Dynamic => {},
                    else => |e| return e,
                }
            }
            const v = if (func.constructor != null)
                try self.constructorResult(st) orelse return self.finish(i, try self.typeVal(st.R))
            else
                last;
            if (self.prof) |p| p.modes[@intFromEnum(st.mode)] += 1;
            switch (st.mode) {
                .macro => {
                    const x = try self.astOf(v, at);
                    if (st.outline) return self.finish(i, try self.astVal(x));
                    if (st.expansion_cache) |cache| try cache.put(self.a, f.node.call, x);
                    f.scope = st.caller;
                    f.cx = st.ccx;
                    const stable = st.expansion_cache != null or (st.direct_macro and f.slot != null and
                        try @import("expansion.zig").privateTemplate(self, func));
                    return self.expand(i, x, stable);
                },
                .inl => {
                    // what it gives is the caller's
                    var r = v;
                    if (st.ver) |own| if (r.loc == .reg and r.loc.reg.ver == own) {
                        r.loc.reg.ver = st.ccx.?;
                    };
                    return self.finish(i, r);
                },
                .ct => {
                    // comptime(any): the body's own type, known while compiling
                    var R = st.R;
                    if (deref(R).raw == .any and !self.isPtr(R)) {
                        R = deref(v.T);
                        if (!self.isCt(R)) R = try self.withComptime(R, true);
                    }
                    const r = try ops.convert(self, null, v, R, at);
                    if (st.key.len != 0 or !self.levels(st.R)[0].@"volatile") {
                        if (st.key.len != 0) {
                            // the arguments as they were given, for @whereargs
                            const args = try self.a.alloc(Val, st.pvals.items.len);
                            for (st.pvals.items, args) |pv, *a| a.* = try ops.value(self, null, pv, at);
                            try func.cache.put(self.a, st.key, .{ .val = r, .args = args });
                        }
                    }
                    if (deref(r.T).raw == .type and !self.isPtr(r.T)) {
                        const t = rd(Type, r).*;
                        const n = @intFromEnum(t.raw);
                        if (isUser(t.raw) and n - (@intFromEnum(TypeIdx.Fn) + 1) >= st.made and !self.wherefrom.contains(t.raw))
                            try self.wherefrom.put(self.a, t.raw, func.id);
                    }
                    return self.finish(i, r);
                },
                .interp => return self.finish(i, try ops.convert(self, null, v, st.R, at)),
                .ver => {
                    const ver = st.ver.?;
                    if (ver.given == null) {
                        if (try resolve(self, i, ver, v, at)) return;
                    }
                    if (func.coroutine and !self.plainIs(try self.unq(v.T), .void))
                        return self.fail(srcOf(func.body), "a coroutine body must end in void, use @suspend to yield a value", .{});
                    try returnValue(self, ver, v, st.R, at);
                    if (st.declaring) return self.finish(i, try self.typeVal(st.R));
                    if (st.sig != null) return emitFnptr(self, i);
                    return emitCall(self, i);
                },
            }
        },
        else => unreachable,
    }
}

/// Bind one fixed runtime parameter, passing references by address.
pub fn runtimeParam(self: *State, ver: *Version, t: Type, index: u8) Error!Val {
    const ref = t.decorators.@"&";
    const d = try self.newReg(ver, if (ref) try self.ptrTo(deref(t)) else t);
    if (self.isPtr(ver.regs.items[d]) or self.isCInt(ver.regs.items[d]))
        ver.addresses.define(d, .{ .origin = .parameter, .id = index });
    try self.emit(ver, .{ .arg = .{ .idx = index, .d = d } });
    return regVal(ver, d, t, ref);
}

pub fn returnValue(self: *State, ver: *Version, v: Val, result: Type, at: ?SrcRef) Error!void {
    if (ver.coroutine or (deref(result).raw == .void and !self.isPtr(result))) {
        try self.emit(ver, .{ .ret = cir.Reg_term });
    } else {
        const r = try ops.convert(self, ver, v, result, at);
        const out = if (result.decorators.@"&") try self.addrOf(ver, r, at) else try self.materialize(ver, r, at);
        ver.addresses.result = ver.addresses.get(out);
        try self.emit(ver, .{ .ret = out });
    }
    if (ver.coroutine) try regframe.make(self, ver);
    ver.done = true;
}

/// the `as` bound where the function was written, when it isn't the builtin
/// one and v isn't a T already: v goes through it on the way in. not for a
/// reference (it has to be the same storage), nor @any(), type or ast
/// parameters, which take what they're given (and keep `as` from running on
/// its own arguments)
fn userAs(self: *State, st: *CallSt, T: Type, v: Val) Error!?Val {
    if (T.decorators.@"&" or isBareAst(self, T)) return null;
    if (!self.isPtr(T) and (T.raw == .any or T.raw == .type)) return null;
    if (teq(try self.unq(v.T), try self.unq(T))) return null;
    const x = (if (st.prepared) |p| p.conversion else (try self.findName(st.func.scope, "as")) orelse null) orelse return null;
    const t = deref(x.T);
    if (!self.isPtr(t) and t.raw == .builtin and rd(B, x).* == .as) return null;
    return x;
}

/// one of a @var()'s arguments, as its element type takes it
fn restItem(self: *State, st: *CallSt, v: Val, at: ?SrcRef) Error!void {
    const E = st.rest.?;
    const x = if (isBareAst(self, E)) v else try ops.convert(self, st.ccx, v, E, at);
    try st.rest_items.append(self.a, try self.astOf(x, at));
}

/// v given for the parameter name, a T: through the function's `as` if it
/// has its own, as it is otherwise
fn argParam(self: *State, i: usize, st: *CallSt, pid: SrcRef, T: Type, v: Val, at: ?SrcRef) Error!void {
    const f = self.fr(i);
    if (st.runtime_arg.get() == null and !self.isCt(v.T)) st.runtime_arg = .init(at orelse srcOf(f.node));
    if (try userAs(self, st, T, v)) |x| {
        try st.ptypes.append(self.a, T);
        f.step = 6;
        const args = try self.a.alloc(Arg, 2);
        args[0] = .{ .val = v };
        args[1] = .{ .val = try self.typeVal(T) };
        try self.push(.{ .tag = .eval, .node = f.node, .scope = st.caller, .cx = st.ccx, .base = 0 });
        return self.callValue(self.frames.items.len - 1, x, args);
    }
    try param(self, st, pid, T, try ops.convert(self, st.ccx, v, T, at), at);
    f.step = 0;
}

pub fn param(self: *State, st: *CallSt, pid: SrcRef, T0: Type, v: Val, at: ?SrcRef) Error!void {
    var T = T0;
    if (T.decorators.@"&" and T.raw == .ast and self.levels(T).len == 1) T = v.T;
    try st.ptypes.append(self.a, T);
    try st.pvals.append(self.a, v);
    if (st.prepared == null) try self.bindId(st.callee, pid, v, at);
    st.pi += 1;
}

/// a function as a function pointer: its version for the pointer's signature
pub fn startSigCall(self: *State, i: usize, func: *Function, T: Type) Error!void {
    const ts = self.entry(T).?.fnptr;
    const args = try self.a.alloc(Arg, ts.len - 1);
    for (ts[0 .. ts.len - 1], 0..) |t, k| args[k] = .{ .val = try self.newMem(t) };
    try startCall(self, i, func, args, false);
    const st = self.fr(i).p.call;
    if (st.prepared) |p| try restoreScope(self, st, p, null);
    st.sig = T;
}
fn sigFail(self: *State, st: *CallSt, at: ?SrcRef) Error {
    return self.fail(at, "this function doesn't have the signature of a {f}", .{fmt.fmtT(self, st.sig.?)});
}
/// the version as a function pointer, in the caller
pub fn emitFnptr(self: *State, i: usize) Error!void {
    const f = self.fr(i);
    const st = f.p.call;
    const cx = st.ccx.?;
    const d = try self.newReg(cx, st.sig.?);
    cx.body().addresses.define(d, .{ .origin = .function, .id = st.ver.?.id });
    try self.emit(cx, .{ .@"fn" = .{ .fnid = st.ver.?.id, .d = d } });
    return self.finish(i, regVal(cx, d, st.sig.?, false));
}

/// the call of ver in cx: the register its result is in
fn callRegs(self: *State, st: *CallSt, ver: *Version, cx: *Version, at: ?SrcRef) Error!Reg {
    var args: List(Reg) = .empty;
    for (st.ptypes.items, st.pvals.items) |pt, v| {
        if (noArg(self, pt, v)) continue;
        if (pt.decorators.@"&") try args.append(self.a, try self.addrOf(cx, v, at)) else try args.append(self.a, try self.materialize(cx, v, at));
    }
    try args.append(self.a, cir.Reg_term);
    const fp = try self.newReg(cx, try self.fnptrOf(ver.args, ver.ret));
    try self.emit(cx, .{ .@"fn" = .{ .fnid = ver.id, .d = fp } });
    const d = try self.newReg(cx, ver.ret);
    State.callAddress(cx, ver, args.items, d);
    try self.emit(cx, .{ .call = .{ .@"fn" = fp, .d = d, .args = args.items.ptr } });
    // its result type isn't known yet: these get it when it is
    if (ver.given == null) {
        try ver.pending_regs.append(self.a, .{ .ver = cx, .r = fp, .fnptr = true });
        try ver.pending_regs.append(self.a, .{ .ver = cx, .r = d, .fnptr = false });
    }
    return d;
}

/// whether a version does anything when it's called
fn hasCode(ver: *Version) bool {
    for (ver.ir.items) |n| switch (n.node) {
        .arg, .ret => {},
        else => return true,
    };
    return false;
}

/// a call of an @any() result's version: what it gives once its body has
/// given it, its own type meanwhile
fn callInferred(self: *State, i: usize, ver: *Version, ref: bool, at: ?SrcRef) Error!void {
    const st = self.fr(i).p.call;
    if (ver.given) |g| {
        st.R = g;
        if (ver.ct_result) |r| {
            if (hasCode(ver)) _ = try callRegs(self, st, ver, st.ccx.?, at);
            return self.finish(i, r);
        }
        return emitCall(self, i);
    }
    var R = self.mk(ver.pending.?);
    R.decorators.@"&" = ref;
    st.R = R;
    return emitCall(self, i);
}

// Inspect only suspensions retained after speculative lowering.
fn coroutineResult(self: *State, ver: *Version, at: ?SrcRef) Error!Type {
    var result: ?Type = null;
    var literal = false;
    for (ver.ir.items) |it| {
        if (it.node != .@"suspend") continue;
        const r = it.node.@"suspend";
        const t = if (r == cir.Reg_term) self.mk(.void) else try self.unq(ver.regs.items[r]);
        if (t.raw == .int) {
            literal = true;
            continue;
        }
        if (result) |expected| {
            if (!teq(expected, t)) return self.fail(it.loc.*, "coroutine yields {f}, expected {f}", .{ fmt.fmtT(self, t), fmt.fmtT(self, expected) });
        }
        result = t;
    }
    const t = result orelse self.mk(if (literal) .sint else .void);
    try self.checkRuntime(t, at);
    if (literal and self.plainIs(t, .void)) return self.fail(at, "cannot mix empty and valued coroutine results", .{});
    if (ver.suspend_literals.items.len != 0) for (ver.ir.items) |*it| {
        if (it.node != .rom) continue;
        const rom = &it.node.rom;
        if (ver.regs.items[rom.d].raw != .int) continue;
        const value = try ops.convert(self, null, ver.suspend_literals.items[rom.off], t, it.loc.*);
        rom.off = try self.romConst(value.loc.mem[0..try self.size(t)]);
        ver.regs.items[rom.d] = t;
    };
    return t;
}

/// the body of an @any() result's version gave v: its type is the result
/// type, from now on and for the calls made meanwhile. true if the call is
/// done (a compile-time result)
fn resolve(self: *State, i: usize, ver: *Version, v: Val, at: ?SrcRef) Error!bool {
    const st = self.fr(i).p.call;
    const ph = ver.pending.?;
    defer _ = self.pending.remove(ph);
    const ref = st.R.decorators.@"&";
    if (ver.coroutine) {
        const result = try coroutineResult(self, ver, at);
        ver.given = result;
        ver.ret = result;
        st.R = result;
        return false;
    }
    if (self.isCt(v.T)) {
        if (ver.pending_regs.items.len != 0)
            return self.fail(at, "this function gives a compile-time value, but it's called at runtime while it's lowered", .{});
        // a reference stays one: what it refers to is the result
        ver.ct_result = if (ref) v else try ops.value(self, null, v, at);
        ver.ret = self.mk(.void);
        ver.given = self.mk(.void);
        try self.emit(ver, .{ .ret = cir.Reg_term });
        ver.done = true;
        if (hasCode(ver)) _ = try callRegs(self, st, ver, st.ccx.?, at);
        try self.finish(i, ver.ct_result.?);
        return true;
    }
    const T = try self.unq(v.T);
    if (T.raw == ph and !self.isPtr(T)) return self.fail(at, "this function's result is only ever its own result: it has no type", .{});
    var G = T;
    G.decorators.@"&" = ref;
    ver.given = G;
    ver.ret = if (ref) try self.ptrTo(T) else T;
    for (ver.pending_regs.items) |p| {
        const t = if (p.fnptr) try self.fnptrOf(ver.args, ver.ret) else ver.ret;
        p.ver.body().regs.items[p.r] = deref(t);
    }
    st.R = G;
    return false;
}

/// Initialize the argument registers in a fresh frame without running the body.
fn instantiate(self: *State, i: usize, st: *CallSt, ver: *Version, at: ?SrcRef) Error!void {
    const frame = ver.framed orelse return self.fail(at, "recursive coroutine frame has no known size", .{});
    const empty = try self.newMem(frame.T);
    const instance = if (st.ccx) |cx| regVal(cx, try self.materialize(cx, empty, at), frame.T, false) else empty;
    var arg: usize = 0;
    for (st.ptypes.items, st.pvals.items) |pt, v| {
        if (noArg(self, pt, v)) continue;
        const field = frame.fields[regframe.first_register + arg];
        const dest = try self.subVal(st.ccx, instance, field.off, field.T, at);
        const value = if (pt.decorators.@"&") try ops.where(self, st.ccx, v, at) else v;
        _ = try ops.assign(self, st.ccx, dest, value, at);
        arg += 1;
    }
    return self.finish(i, instance);
}

pub fn emitCall(self: *State, i: usize) Error!void {
    const f = self.fr(i);
    const st = f.p.call;
    const at = srcOf(f.node);
    const ver = st.ver.?;
    if (ver.coroutine) return instantiate(self, i, st, ver, at);
    const cx = st.ccx.?;
    const d = try callRegs(self, st, ver, cx, at);
    if (deref(st.R).raw == .void and !self.isPtr(st.R)) return self.finish(i, try self.voidVal());
    // a reference result: d holds where it is
    return self.finish(i, regVal(cx, d, st.R, st.R.decorators.@"&"));
}

/// The program's function, called after the top level with argc and argv
/// if it takes them. A callable is a program too: the top level gives it
/// (init returns it), and its () runs with it first.
pub fn programFn(self: *State, v: Val) Error!Val {
    const t = deref(v.T);
    const callable = t.raw != .Fn;
    const fv: Val = if (callable) blk: {
        const m = (try self.member(t, "()")).?;
        break :blk try ops.memberOf(self, null, null, m, null);
    } else v;
    const func = self.functions.items[rd(u32, fv).*];
    const at = func.loc.get();
    const off: usize = @intFromBool(callable);
    const n = func.params.len - @min(off, func.params.len);
    if (n != 0 and n != 2)
        return self.fail(at, "the program's function takes nothing, or argc and argv", .{});
    // called from a function of its own, after the top level
    const caller = try self.newVersion(null, &.{}, self.mk(.sint));
    const args = try self.a.alloc(Arg, off + n);
    var cargs: List(Type) = .empty;
    if (callable) {
        try self.checkRuntime(t, at);
        const r = try self.newReg(caller, t);
        try self.emit(caller, .{ .arg = .{ .idx = 0, .d = r } });
        args[0] = .{ .val = regVal(caller, r, t, false) };
        try cargs.append(self.a, t);
        self.main_self = true;
    }
    if (n == 2) {
        self.main_args = true;
        const argc = try self.newReg(caller, self.mk(.sint));
        try self.emit(caller, .{ .arg = .{ .idx = @intCast(off), .d = argc } });
        const pchar = try self.ptrTo(try self.ptrTo(self.mk(.schar)));
        const argv = try self.newReg(caller, pchar);
        try self.emit(caller, .{ .arg = .{ .idx = @intCast(off + 1), .d = argv } });
        args[off] = .{ .val = regVal(caller, argc, self.mk(.sint), false) };
        args[off + 1] = .{ .val = regVal(caller, argv, pchar, false) };
        try cargs.append(self.a, self.mk(.sint));
        try cargs.append(self.a, pchar);
    }
    caller.args = cargs.items;
    try self.push(.{ .tag = .eval, .node = .{ .call = &.{} }, .scope = self.root, .cx = caller, .base = 0 });
    try startCall(self, self.frames.items.len - 1, func, args, false);
    self.fr(self.frames.items.len - 1).p.call.program = true;
    try self.run(0);
    const r = self.pop();
    if (!teq(deref(r.T), self.mk(.sint))) return self.fail(at, "the program's function gives an @sint(), the exit code, not a {f}", .{fmt.fmtT(self, r.T)});
    try self.emit(caller, .{ .ret = try self.materialize(caller, r, at) });
    caller.done = true;
    self.main = caller;
    return v;
}
