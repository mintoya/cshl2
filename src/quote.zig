//! ' builds syntax. Every ` in it, at any depth, belongs to it; \` keeps one
//! for later and .. spreads every node of a call.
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
const teq = State.teq;
const builtinNamed = State.builtinNamed;
const Field = State.Field;
const CallSt = lower.CallSt;
const ApplySt = lower.ApplySt;
const QuoteSt = lower.QuoteSt;
const BargsSt = lower.BargsSt;
const FileSt = lower.FileSt;
const MethodSt = lower.MethodSt;

/// Compile a quote's shape once. The unquoted expressions still run on
/// each use, with the current scope, in the order they appear.
pub const Plan = struct {
    root: Template,
    jobs: []const Template,
};

const Template = union(enum) {
    literal: Ast,
    input: usize,
    spread: usize,
    call: []const Template,

    fn make(a: Allocator, node: Ast, jobs: *List(Template)) Allocator.Error!Template {
        if (node != .call or node.call.len == 0) return .{ .literal = node };
        const items = node.call;
        if (items.len == 2 and isId(items[0], "\\")) return .{ .literal = items[1] };
        if (items.len == 2 and isId(items[0], "`")) {
            // Any unquotes inside this one supply its inputs.
            const expr = try make(a, items[1], jobs);
            try jobs.append(a, expr);
            return .{ .input = jobs.items.len - 1 };
        }
        const before = jobs.items.len;
        const children = try a.alloc(Template, items.len);
        for (items, children) |it, *out| {
            if (it == .call and it.call.len == 2 and isId(it.call[0], "..") and it.call[1] == .call and
                it.call[1].call.len == 2 and isId(it.call[1].call[0], "`"))
            {
                out.* = .{ .spread = (try make(a, it.call[1], jobs)).input };
            } else out.* = try make(a, it, jobs);
        }
        const t: Template = .{ .call = children };
        if (jobs.items.len == before) return .{ .literal = try t.render(a, &.{}) };
        return t;
    }

    fn render(t: Template, a: Allocator, inputs: []const Ast) Allocator.Error!Ast {
        switch (t) {
            .literal => |x| return x,
            .input => |n| return inputs[n],
            .spread => unreachable, // consumed by the enclosing call
            .call => |children| {
                var items = try List(Ast).initCapacity(a, children.len);
                for (children) |child| {
                    if (child == .spread) {
                        const r = inputs[child.spread];
                        if (r == .call) try items.appendSlice(a, r.call) else try items.append(a, r);
                    } else try items.append(a, try child.render(a, inputs));
                }
                return .{ .call = items.items };
            },
        }
    }
};

pub fn planFor(self: *State, node: *const Ast) Error!*const Plan {
    const entry = try self.quotes.getOrPut(self.a, node);
    if (!entry.found_existing) {
        var jobs: List(Template) = .empty;
        const root = try Template.make(self.a, node.*, &jobs);
        entry.value_ptr.* = try self.new(Plan, .{ .root = root, .jobs = jobs.items });
    }
    return entry.value_ptr.*;
}

pub fn start(self: *State, i: usize, node: *const Ast) Error!void {
    const plan = try planFor(self, node);
    if (plan.root == .literal) return self.finish(i, try self.astVal(plan.root.literal));
    self.become(i, .quote, .{ .quote = .{ .plan = plan, .results = try self.a.alloc(Ast, plan.jobs.len) } });
}

pub fn stQuote(self: *State, i: usize) Error!void {
    const f = self.fr(i);
    const st = &f.p.quote;
    if (st.k != 0) st.results[st.k - 1] = try toAst(self, f.cx, self.pop(), srcOf(f.node));
    const inputs = st.results[0..st.k];
    if (st.k < st.plan.jobs.len) {
        const e = try st.plan.jobs[st.k].render(self.a, inputs);
        st.k += 1;
        return self.pushEval(e, f.scope, f.cx);
    }
    return self.finish(i, try self.astVal(try st.plan.root.render(self.a, inputs)));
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
