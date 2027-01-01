const std = @import("std");
const Ast = @import("ast.zig");
const parse = @import("parse.zig");
const lower = @import("lower.zig");
const cgen = @import("cgen.zig");
const deps = @import("deps.zig");
const clap = @import("clap");
test "inc" {
    _ = Ast;
    _ = parse;
    _ = @import("types.zig");
    _ = @import("ir.zig");
    _ = lower;
    _ = cgen;
}

pub fn main(init: std.process.Init) !void {
    // One allocator for the whole run, left to the OS on exit: compile-time
    // values are built once and stay.
    const arena = std.heap.c_allocator;

    const params = comptime clap.parseParamsComptime(
        \\-h, --help      Display this help and exit.
        \\--ast           Print the file's ast instead of running it.
        \\--emit-c        Print the program as C instead of running it.
        \\--comptime-ir   Interpret eligible compile-time calls using IR (default).
        \\--comptime-ast  Disable IR interpretation for compile-time calls.
        \\--profile       Print where compiling the file spent its time.
        \\--reuse-registers  Give values whose lives don't overlap one C variable: smaller stacks, harder to read C.
        \\--test <dir>    Run every .cshl file in dir: each is a program that exits 0, or fails with the error its first line names.
        \\--zig <path>    The zig whose `zig cc` compiles the C (default: zig).
        \\<file>...       The .cshl file to run, then the arguments the program gets (after -- if they start with -).
        \\
    );
    const parsers = comptime .{ .file = clap.parsers.string, .dir = clap.parsers.string, .path = clap.parsers.string };
    var cdiag: clap.Diagnostic = .{};
    var res = clap.parse(clap.Help, &params, parsers, init.minimal.args, .{
        .diagnostic = &cdiag,
        .allocator = init.gpa,
    }) catch |err| {
        try cdiag.reportToFile(init.io, .stderr(), err);
        std.process.exit(2);
    };
    defer res.deinit();

    if (res.args.help != 0)
        return clap.helpToFile(init.io, .stderr(), clap.Help, &params, .{});
    const zig = res.args.zig orelse "zig";
    execution_mode = if (res.args.@"comptime-ast" != 0) .ast else .ir;
    reuse_registers = res.args.@"reuse-registers" != 0;
    if (res.args.@"test") |dir| std.process.exit(try runTests(init, arena, dir, zig));
    const files = res.positionals[0];
    const path = if (files.len > 0) files[0] else {
        std.debug.print("ccshl: missing <file>; see --help\n", .{});
        std.process.exit(2);
    };

    const s = try lower.State.create(arena, init.io);
    if (res.args.ast != 0) {
        const file = try arena.create(Ast.FileItem);
        file.* = try .fromfileAlloc(arena, init.io, try arena.dupeSentinel(u8, path, 0));
        var diag: parse.Diagnostic = .{};
        const tree = parse.parse(s, file, &diag) catch |err| switch (err) {
            error.SyntaxError => {
                report(path, file.bytes(), diag.off, diag.msg);
                std.process.exit(1);
            },
            else => return err,
        };
        std.debug.print("{f}\n", .{tree.fmt(s)});
        return;
    }

    s.zig = zig;
    s.engine.mode = execution_mode;
    var prof: lower.Prof = .{};
    if (res.args.profile != 0) s.prof = &prof;
    const t_start = std.Io.Timestamp.now(init.io, .awake);
    const code = compile(s, path) catch |err| switch (err) {
        error.CompileError => {
            reportDiag(s, path);
            std.process.exit(1);
        },
        else => return err,
    };
    if (s.prof) |p| {
        const total = t_start.durationTo(std.Io.Timestamp.now(init.io, .awake)).nanoseconds;
        var buf: [4096]u8 = undefined;
        var w = std.Io.File.stderr().writer(init.io, &buf);
        try w.interface.print("compile: {d:.1} ms in all; lowering {d:.1} ms, C {d:.1} ms\n", .{
            @as(f64, @floatFromInt(total)) / 1e6, @as(f64, @floatFromInt(prof_lower_ns)) / 1e6, @as(f64, @floatFromInt(prof_cgen_ns)) / 1e6,
        });
        try p.report(s, &w.interface);
        try w.interface.flush();
    }
    if (res.args.@"emit-c" != 0) {
        var buf: [4096]u8 = undefined;
        var out = std.Io.File.stdout().writer(init.io, &buf);
        try out.interface.writeAll(code);
        try out.interface.flush();
        return;
    }
    // no main: nothing to run. its C is compiled, to an object, which is
    // what a file of @externs is for
    if (!s.hasMain()) {
        _ = try build(init, arena, code, std.fs.path.stem(path), zig, false) orelse std.process.exit(1);
        return;
    }
    const exe = try build(init, arena, code, std.fs.path.stem(path), zig, true) orelse std.process.exit(1);
    // the program's own arguments: what came after the file
    const argv = try arena.alloc([]const u8, files.len);
    argv[0] = exe;
    @memcpy(argv[1..], files[1..]);
    // the program's: it reads, writes and errs where ccshl does
    var child = try std.process.spawn(init.io, .{ .argv = argv });
    const term = try child.wait(init.io);
    std.process.exit(switch (term) {
        .exited => |c| c,
        else => 1,
    });
}

/// --reuse-registers: share storage when emitting C
var reuse_registers = false;
var execution_mode: @import("execution.zig").Mode = .ir;
var prof_lower_ns: u64 = 0;
var prof_cgen_ns: u64 = 0;

/// The file, lowered to C.
fn compile(s: *lower.State, path: []const u8) ![]const u8 {
    // the C file build writes it to, for #line back to its own lines
    const t0 = std.Io.Timestamp.now(s.io, .awake);
    try s.runRoot(path);
    const t1 = std.Io.Timestamp.now(s.io, .awake);
    var out: std.Io.Writer.Allocating = .init(s.a);
    cgen.emit(s, &out.writer, reuse_registers) catch |e| switch (e) {
        error.WriteFailed => return error.OutOfMemory,
        else => |x| return x,
    };
    prof_lower_ns = @intCast(t0.durationTo(t1).nanoseconds);
    prof_cgen_ns = @intCast(t1.durationTo(std.Io.Timestamp.now(s.io, .awake)).nanoseconds);
    return out.written();
}

/// Compiles C with `zig cc`; the executable's path, or null (with why printed).
/// not linked: an object, for C with no main
fn build(init: std.process.Init, a: std.mem.Allocator, code: []const u8, name: []const u8, zig: []const u8, link: bool) !?[]const u8 {
    const dir = ".zig-cache/cshl-c";
    try std.Io.Dir.cwd().createDirPath(init.io, dir);
    const c_path = try std.fmt.allocPrint(a, "{s}/{s}.c", .{ dir, name });
    const exe_path = try std.fmt.allocPrint(a, "{s}/{s}.{s}", .{ dir, name, if (link) "out" else "o" });
    const cwd = std.Io.Dir.cwd();
    // the headers it read
    const dep_path = try std.fmt.allocPrint(a, "{s}/{s}.d", .{ dir, name });
    // the same C as the last build's, and its executable is there and newer
    // than the headers: zig cc would make the same one, and starting it isn't free
    if (cwd.readFileAlloc(init.io, c_path, a, .limited(1 << 26))) |old| {
        if (std.mem.eql(u8, old, code) and deps.fresh(init.io, a, exe_path, dep_path)) return exe_path;
    } else |_| {}
    // the C is written only once zig cc succeeds, so a failed build is redone
    const tmp_path = try std.fmt.allocPrint(a, "{s}/{s}.tmp.c", .{ dir, name });
    try cwd.writeFile(init.io, .{ .sub_path = tmp_path, .data = code });
    const cc = try std.process.run(a, init.io, .{ .argv = if (link)
        &.{ zig, "cc", "-std=gnu11", "-w", "-MD", "-MF", dep_path, "-o", exe_path, tmp_path }
    else
        &.{ zig, "cc", "-std=gnu11", "-w", "-c", "-MD", "-MF", dep_path, "-o", exe_path, tmp_path } });
    if (!cc.term.success()) {
        std.debug.print("zig cc failed on {s}:\n{s}", .{ tmp_path, cc.stderr });
        return null;
    }
    try cwd.rename(tmp_path, cwd, c_path, init.io);
    return exe_path;
}

fn reportDiag(s: *lower.State, path: []const u8) void {
    if (s.diag.at.get()) |at| switch (at.src.*) {
        .disk => |d| report(d.filename, d.content, at.off, s.diag.msg),
        .memory => std.debug.print("<macro>: error: {s}\n", .{s.diag.msg}),
    } else std.debug.print("{s}: error: {s}\n", .{ path, s.diag.msg });
    for (s.diag.trace) |at| switch (at.src.*) {
        .disk => |d| {
            const line = std.mem.count(u8, d.content[0..at.off], "\n") + 1;
            const col = at.off - (if (std.mem.lastIndexOfScalar(u8, d.content[0..at.off], '\n')) |nl| nl + 1 else 0) + 1;
            std.debug.print("  called at {s}:{d}:{d}\n", .{ d.filename, line, col });
        },
        .memory => {},
    };
}

fn report(path: []const u8, src: []const u8, off: u32, msg: []const u8) void {
    const line = std.mem.count(u8, src[0..off], "\n") + 1;
    const col = off - (if (std.mem.lastIndexOfScalar(u8, src[0..off], '\n')) |nl| nl + 1 else 0) + 1;
    std.debug.print("{s}:{d}:{d}: error: {s}\n", .{ path, line, col, msg });
}

/// Runs each .cshl file in dir; how many failed.
fn runTests(init: std.process.Init, a: std.mem.Allocator, dir: []const u8, zig: []const u8) !u8 {
    var d = try std.Io.Dir.cwd().openDir(init.io, dir, .{ .iterate = true });
    defer d.close(init.io);
    var names: std.ArrayList([]const u8) = .empty;
    var it = d.iterate();
    while (try it.next(init.io)) |e| if (e.kind == .file and std.mem.endsWith(u8, e.name, ".cshl"))
        try names.append(a, try a.dupe(u8, e.name));
    std.mem.sort([]const u8, names.items, {}, struct {
        fn lt(_: void, x: []const u8, y: []const u8) bool {
            return std.mem.lessThan(u8, x, y);
        }
    }.lt);
    // side by side: most of a test's time is waiting on zig cc and the program
    const Pool = struct {
        init: std.process.Init,
        a: std.mem.Allocator,
        dir: []const u8,
        zig: []const u8,
        names: []const []const u8,
        next: std.atomic.Value(usize) = .init(0),
        failed: std.atomic.Value(u8) = .init(0),
        err: ?anyerror = null,

        fn work(p: *@This()) void {
            while (true) {
                const i = p.next.fetchAdd(1, .monotonic);
                if (i >= p.names.len) return;
                const name = p.names[i];
                const why = p.one(name) catch |e| {
                    p.err = e;
                    return;
                };
                if (why) |w| {
                    _ = p.failed.fetchAdd(1, .monotonic);
                    std.debug.print("FAIL {s}: {s}\n", .{ name, w });
                } else std.debug.print("ok   {s}\n", .{name});
            }
        }
        fn one(p: *@This(), name: []const u8) !?[]const u8 {
            const path = try std.fs.path.join(p.a, &.{ p.dir, name });
            return testFile(p.init, p.a, path, name, p.zig);
        }
    };
    var pool: Pool = .{ .init = init, .a = a, .dir = dir, .zig = zig, .names = names.items };
    const workers = @min(names.items.len, std.Thread.getCpuCount() catch 1);
    var group: std.Io.Group = .init;
    for (0..workers) |_| group.concurrent(init.io, Pool.work, .{&pool}) catch pool.work();
    try group.await(init.io);
    if (pool.err) |e| return e;
    const failed = pool.failed.load(.monotonic);
    std.debug.print("{d} of {d} failed\n", .{ failed, names.items.len });
    return failed;
}

fn testFile(init: std.process.Init, a: std.mem.Allocator, path: []const u8, name: []const u8, zig: []const u8) !?[]const u8 {
    const src = try std.Io.Dir.cwd().readFileAlloc(init.io, path, a, .limited(1 << 24));
    // a checkout with CRLF line endings leaves the \r
    const first = std.mem.trimEnd(u8, src[0 .. std.mem.indexOfScalar(u8, src, '\n') orelse src.len], "\r");
    const expect_err: ?[]const u8 = if (std.mem.startsWith(u8, first, "// error: ")) first["// error: ".len..] else null;
    const s = try lower.State.create(a, init.io);
    s.zig = zig;
    s.engine.mode = execution_mode;
    const code = compile(s, path) catch |err| switch (err) {
        error.CompileError => {
            if (expect_err) |e| {
                if (std.mem.indexOf(u8, s.diag.msg, e) != null) return null;
                return try std.fmt.allocPrint(a, "expected the error \"{s}\", got \"{s}\"", .{ e, s.diag.msg });
            }
            return try std.fmt.allocPrint(a, "error: {s}", .{s.diag.msg});
        },
        else => return err,
    };
    if (expect_err) |e| return try std.fmt.allocPrint(a, "expected the error \"{s}\", but it compiled", .{e});
    // a test is a program, `fn [] ii { ... }`: it passes when it exits 0. or
    // it's a module, giving nothing: the C beside it, x.c for x.cshl, is the
    // program, with the module's object linked in
    const stem = try std.fmt.allocPrint(a, "test_{s}", .{std.fs.path.stem(name)});
    const exe = if (s.hasMain())
        try build(init, a, code, stem, zig, true) orelse return "the C didn't compile"
    else blk: {
        const c_main = try std.fmt.allocPrint(a, "{s}.c", .{path[0 .. path.len - ".cshl".len]});
        std.Io.Dir.cwd().access(init.io, c_main, .{}) catch
            return "isn't a program: end it with fn [] ii { ... }, which exits 0 when it holds, or give nothing and put the C program beside it as a .c";
        const obj = try build(init, a, code, stem, zig, false) orelse return "the C didn't compile";
        const host = try std.fmt.allocPrint(a, ".zig-cache/cshl-c/{s}.host.out", .{stem});
        const cc = try std.process.run(a, init.io, .{ .argv = &.{ zig, "cc", "-std=gnu11", "-w", "-o", host, c_main, obj } });
        if (!cc.term.success()) return try std.fmt.allocPrint(a, "{s} didn't compile with the module:\n{s}", .{ c_main, cc.stderr });
        break :blk host;
    };
    const run = try std.process.run(a, init.io, .{ .argv = &.{exe} });
    const code_ok = switch (run.term) {
        .exited => |c| c == 0,
        else => false,
    };
    if (!code_ok) return try std.fmt.allocPrint(a, "exited with {any}; printed {s}", .{ run.term, run.stdout });
    return null;
}
