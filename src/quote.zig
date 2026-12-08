//! ' builds syntax. Every ` in it, at any depth, belongs to it; \` keeps one
//! for later and .. spreads a list.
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

pub fn collect(a: Allocator, node: *const Ast, jobs: *List(*const Ast)) !void {
    if (node.* != .call) return;
    const items = node.call;
    if (isId(items[0], "\\")) return;
    if (isId(items[0], "`") and items.len == 2) {
        try collect(a, &items[1], jobs);
        try jobs.append(a, node);
        return;
    }
    for (items) |*it| try collect(a, it, jobs);
}

pub fn rebuild(self: *State, st: *QuoteSt, node: *const Ast) Error!Ast {
    if (node.* != .call) return node.*;
    const items = node.call;
    if (isId(items[0], "\\") and items.len == 2) return items[1];
    if (isId(items[0], "`") and items.len == 2) return st.results.get(node).?;
    var out: List(Ast) = .empty;
    for (items) |*it| {
        if (it.* == .call and it.call.len == 2 and isId(it.call[0], "..") and it.call[1] == .call and
            it.call[1].call.len == 2 and isId(it.call[1].call[0], "`"))
        {
            const r = st.results.get(&it.call[1]).?;
            // a list spreads into its items; anything else is one item
            if (r == .call and r.call.len > 0 and isId(r.call[0], "[]")) try out.appendSlice(self.a, r.call[1..]) else try out.append(self.a, r);
            continue;
        }
        try out.append(self.a, try rebuild(self, st, it));
    }
    return .{ .call = out.items };
}

pub fn stQuote(self: *State, i: usize) Error!void {
    const f = self.fr(i);
    const st = f.p.quote;
    const at = srcOf(f.node);
    if (f.step == 1) {
        const v = self.pop();
        try st.results.put(self.a, st.jobs.items[st.k - 1], try toAst(self, f.cx, v, at));
    }
    if (st.k < st.jobs.items.len) {
        const job = st.jobs.items[st.k];
        st.k += 1;
        f.step = 1;
        const e = try rebuild(self, st, &job.call[1]);
        return self.pushEval(e, f.scope, f.cx);
    }
    return self.finish(i, try self.astVal(try rebuild(self, st, &st.root)));
}

/// what an unquote splices: asts, integers and strings
pub fn toAst(self: *State, cx: ?*Version, v: Val, at: ?SrcRef) Error!Ast {
    const t = deref(v.T);
    if ((t.raw == .ast or t.raw == .inlineast) and !self.isPtr(t)) return rd(Ast, v).*;
    // what's spliced is read while compiling
    try self.readNow(cx, v, at);
    if (t.raw == .int and !self.isPtr(t) or self.isCInt(t)) {
        var w: std.Io.Writer.Allocating = .init(self.a);
        (try self.bigOf(cx, v, at)).format(&w.writer) catch return error.OutOfMemory;
        return self.synth(.num, w.written());
    }
    if (self.entry(t)) |e| if (e == .arr and (e.arr.elem.raw == .uchar or e.arr.elem.raw == .schar)) {
        var w: std.Io.Writer.Allocating = .init(self.a);
        for (try self.strOf(cx, v, at)) |ch| switch (ch) {
            '"' => w.writer.writeAll("\\\"") catch return error.OutOfMemory,
            '\\' => w.writer.writeAll("\\\\") catch return error.OutOfMemory,
            '\n' => w.writer.writeAll("\\n") catch return error.OutOfMemory,
            0 => w.writer.writeAll("\\0") catch return error.OutOfMemory,
            else => w.writer.writeByte(ch) catch return error.OutOfMemory,
        };
        return self.synth(.str, w.written());
    };
    return self.fail(at, "only asts, integers and strings can be spliced, not a {f}", .{fmt.fmtT(self, t)});
}
