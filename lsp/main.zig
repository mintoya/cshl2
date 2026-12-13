//! cshl-lsp: a language server over stdio. What a name means in cshl is what
//! running the compile-time code makes it, so this runs the compiler itself
//! on each open file and reports what it found. Nothing is built or run: the
//! compiler goes as far as lower.State.runRoot.
const std = @import("std");
const clap = @import("clap");
const cshl = @import("cshl");
const lower = cshl.lower;
const SrcRef = cshl.ast.SrcRef;
const Allocator = std.mem.Allocator;

const Server = struct {
    gpa: Allocator,
    io: std.Io,
    zig: []const u8,
    out: *std.Io.Writer,
    /// open documents' text, by uri
    docs: std.StringHashMapUnmanaged([]const u8) = .empty,
    /// documents to check once the messages waiting are handled
    dirty: std.StringHashMapUnmanaged(void) = .empty,
    /// for each root checked, the other files it put diagnostics on: cleared
    /// when it's checked again and they're gone
    others: std.StringHashMapUnmanaged([]const []const u8) = .empty,
    /// what each expression in each checked document gave, by uri: kept
    /// from the last check, so hovering works while the text is mid-edit
    hovers: std.StringHashMapUnmanaged(Hovers) = .empty,
    shutdown: bool = false,

    const Hovers = struct {
        arena: std.heap.ArenaAllocator,
        items: []const Hover,
    };
    /// bytes start..end of the document gave what text says
    const Hover = struct { start: u32, end: u32, text: []const u8 };

    fn deinit(self: *Server) void {
        var h = self.hovers.valueIterator();
        while (h.next()) |x| x.arena.deinit();
        self.hovers.deinit(self.gpa);
        var o = self.others.valueIterator();
        while (o.next()) |us| {
            for (us.*) |u| self.gpa.free(u);
            self.gpa.free(us.*);
        }
        self.others.deinit(self.gpa);
        var d = self.docs.iterator();
        while (d.next()) |kv| {
            self.gpa.free(kv.key_ptr.*);
            self.gpa.free(kv.value_ptr.*);
        }
        self.docs.deinit(self.gpa);
        self.dirty.deinit(self.gpa);
    }

    fn send(self: *Server, msg: anytype) !void {
        var body: std.Io.Writer.Allocating = .init(self.gpa);
        defer body.deinit();
        try std.json.Stringify.value(msg, .{ .emit_null_optional_fields = false }, &body.writer);
        try self.out.print("Content-Length: {d}\r\n\r\n", .{body.written().len});
        try self.out.writeAll(body.written());
        try self.out.flush();
    }

    fn handle(self: *Server, a: Allocator, msg: std.json.Value) !void {
        if (msg != .object) return;
        const o = msg.object;
        const method = if (o.get("method")) |m| (if (m == .string) m.string else return) else return;
        const id = o.get("id");
        const params = o.get("params");

        if (std.mem.eql(u8, method, "initialize")) {
            return self.send(.{ .jsonrpc = "2.0", .id = id.?, .result = .{
                .capabilities = .{
                    // whole documents on change
                    .textDocumentSync = .{ .openClose = true, .change = 1, .save = .{ .includeText = false } },
                    .hoverProvider = true,
                },
                .serverInfo = .{ .name = "cshl-lsp" },
            } });
        }
        if (std.mem.eql(u8, method, "shutdown")) {
            self.shutdown = true;
            return self.send(.{ .jsonrpc = "2.0", .id = id.?, .result = null });
        }
        if (std.mem.eql(u8, method, "exit")) std.process.exit(if (self.shutdown) 0 else 1);

        if (std.mem.eql(u8, method, "textDocument/didOpen")) {
            const doc = field(params, "textDocument") orelse return;
            const uri = str(field(doc, "uri")) orelse return;
            const text = str(field(doc, "text")) orelse return;
            return self.setDoc(uri, text);
        }
        if (std.mem.eql(u8, method, "textDocument/didChange")) {
            const uri = str(field(field(params, "textDocument"), "uri")) orelse return;
            const changes = field(params, "contentChanges") orelse return;
            if (changes != .array or changes.array.items.len == 0) return;
            // full sync: the last change is the whole text
            const text = str(field(changes.array.items[changes.array.items.len - 1], "text")) orelse return;
            return self.setDoc(uri, text);
        }
        if (std.mem.eql(u8, method, "textDocument/didSave")) {
            const uri = str(field(field(params, "textDocument"), "uri")) orelse return;
            if (self.docs.getKey(uri)) |k| try self.dirty.put(self.gpa, k, {});
            return;
        }
        if (std.mem.eql(u8, method, "textDocument/didClose")) {
            const uri = str(field(field(params, "textDocument"), "uri")) orelse return;
            if (self.hovers.fetchRemove(uri)) |kv| {
                var ar = kv.value.arena;
                ar.deinit();
            }
            if (self.docs.fetchRemove(uri)) |kv| {
                _ = self.dirty.remove(kv.key);
                try self.clearOthers(a, kv.key, &.{});
                try self.publish(kv.key, &.{});
                if (self.others.fetchRemove(kv.key)) |o2| {
                    for (o2.value) |u| self.gpa.free(u);
                    self.gpa.free(o2.value);
                }
                self.gpa.free(kv.value);
                self.gpa.free(kv.key);
            }
            return;
        }
        if (std.mem.eql(u8, method, "textDocument/hover")) {
            // what's waiting is worked out first, so it's of the text as it is
            try self.checkDirty();
            const uri = str(field(field(params, "textDocument"), "uri")) orelse return;
            const pos = field(params, "position");
            const line = int(field(pos, "line")) orelse return;
            const char = int(field(pos, "character")) orelse return;
            const text = try self.hoverText(a, uri, line, char);
            if (text) |t| return self.send(.{ .jsonrpc = "2.0", .id = id.?, .result = .{
                .contents = .{ .kind = "markdown", .value = t },
            } });
            return self.send(.{ .jsonrpc = "2.0", .id = id.?, .result = null });
        }
        // a request this doesn't answer yet
        if (id) |i| return self.send(.{ .jsonrpc = "2.0", .id = i, .@"error" = .{
            .code = -32601,
            .message = "not handled by cshl-lsp",
        } });
    }

    fn setDoc(self: *Server, uri: []const u8, text: []const u8) !void {
        const gop = try self.docs.getOrPut(self.gpa, uri);
        if (gop.found_existing) {
            self.gpa.free(gop.value_ptr.*);
        } else {
            gop.key_ptr.* = try self.gpa.dupe(u8, uri);
        }
        gop.value_ptr.* = try self.gpa.dupe(u8, text);
        try self.dirty.put(self.gpa, gop.key_ptr.*, {});
    }

    fn checkDirty(self: *Server) !void {
        while (self.dirty.count() > 0) {
            var it = self.dirty.keyIterator();
            const uri = it.next().?.*;
            _ = self.dirty.remove(uri);
            var arena: std.heap.ArenaAllocator = .init(self.gpa);
            defer arena.deinit();
            try self.check(arena.allocator(), uri);
        }
    }

    /// runs the compiler with uri's file as the root, every open document
    /// read as the editor has it
    fn check(self: *Server, a: Allocator, uri: []const u8) !void {
        const path = try uriToPath(a, uri) orelse return;
        const s = try lower.State.create(a, self.io);
        s.zig = self.zig;
        var docs = self.docs.iterator();
        while (docs.next()) |d| if (try uriToPath(a, d.key_ptr.*)) |p|
            try s.sources.put(a, p, d.value_ptr.*);

        var by_file: std.StringArrayHashMapUnmanaged(std.ArrayList(Diagnostic)) = .empty;
        try by_file.put(a, uri, .empty);
        s.print_logs = false;
        var seen: lower.Seen = .{ .path = path };
        s.seen = &seen;
        const failed = if (s.runRoot(path)) |_| false else |err| switch (err) {
            error.CompileError => true,
            error.OutOfMemory => return err,
        };
        s.seen = null;
        try self.keepHovers(s, &seen, uri);
        for (s.logs.items) |l| try logAt(a, l, path, by_file.getPtr(uri).?);
        if (failed) try self.collect(a, s, path, uri, &by_file);

        var others: std.ArrayList([]const u8) = .empty;
        for (by_file.keys(), by_file.values()) |u, ds| {
            try self.publish(u, ds.items);
            if (!std.mem.eql(u8, u, uri)) try others.append(a, u);
        }
        try self.clearOthers(a, uri, others.items);
        const gop = try self.others.getOrPut(self.gpa, uri);
        if (gop.found_existing) {
            for (gop.value_ptr.*) |u| self.gpa.free(u);
            self.gpa.free(gop.value_ptr.*);
        } else gop.key_ptr.* = self.docs.getKey(uri).?;
        const kept = try self.gpa.alloc([]const u8, others.items.len);
        for (kept, others.items) |*k, u| k.* = try self.gpa.dupe(u8, u);
        gop.value_ptr.* = kept;
    }

    /// seen's expressions as text: the code, what it gave, and its type
    fn keepHovers(self: *Server, s: *lower.State, seen: *lower.Seen, uri: []const u8) !void {
        const src = self.docs.get(uri) orelse return;
        var arena: std.heap.ArenaAllocator = .init(self.gpa);
        errdefer arena.deinit();
        const a = arena.allocator();
        const items = try a.alloc(Hover, seen.recs.count());
        for (seen.recs.keys(), seen.recs.values(), items) |k, r, *h| {
            const start = lower.Seen.startOf(k);
            const end = if (lower.Seen.endOf(k) <= src.len) cshl.fmt.closeBrackets(src, start, lower.Seen.endOf(k)) else lower.Seen.endOf(k);
            var w: std.Io.Writer.Allocating = .init(a);
            const code = if (end <= src.len) src[start..end] else "";
            // the code on one line, and not too much of it
            var shown: std.ArrayList(u8) = .empty;
            var space = false;
            for (code) |c| {
                if (std.ascii.isWhitespace(c)) {
                    space = true;
                    continue;
                }
                if (space and shown.items.len > 0) try shown.append(a, ' ');
                space = false;
                try shown.append(a, c);
            }
            if (shown.items.len > 60) {
                shown.items.len = 57;
                try shown.appendSlice(a, "...");
            }
            try w.writer.writeAll(shown.items);
            const T = lower.State.deref(r.T);
            if (r.bytes) |b| if (b.len > 0 or T.raw == .void)
                try w.writer.print("  →  {f}", .{cshl.fmt.fmtV(s, .{ .T = T, .loc = .{ .mem = @constCast(b.ptr) } })});
            try w.writer.print(" : {f}", .{cshl.fmt.fmtT(s, r.T)});
            if (r.n > 1) try w.writer.print("  (the last of {d})", .{r.n});
            h.* = .{ .start = start, .end = end, .text = w.written() };
        }
        const gop = try self.hovers.getOrPut(self.gpa, self.docs.getKey(uri).?);
        if (gop.found_existing) gop.value_ptr.arena.deinit();
        gop.value_ptr.* = .{ .arena = arena, .items = items };
    }

    /// the expressions at line:char, innermost first, as markdown
    fn hoverText(self: *Server, a: Allocator, uri: []const u8, line: u32, char: u32) !?[]const u8 {
        const src = self.docs.get(uri) orelse return null;
        const hs = self.hovers.get(uri) orelse return null;
        const off = offsetAt(src, .{ .line = line, .character = char });
        var at: std.ArrayList(Hover) = .empty;
        for (hs.items) |h| if (h.start <= off and off < h.end) try at.append(a, h);
        if (at.items.len == 0) return null;
        std.mem.sort(Hover, at.items, {}, struct {
            fn lt(_: void, x: Hover, y: Hover) bool {
                return x.end - x.start < y.end - y.start;
            }
        }.lt);
        var out: std.ArrayList(u8) = .empty;
        try out.appendSlice(a, "```cshl\n");
        for (at.items[0..@min(at.items.len, 4)]) |h| {
            try out.appendSlice(a, h.text);
            try out.append(a, '\n');
        }
        try out.appendSlice(a, "```");
        return out.items;
    }

    /// the files root last put diagnostics on that aren't in now: emptied
    fn clearOthers(self: *Server, a: Allocator, root: []const u8, now: []const []const u8) !void {
        _ = a;
        const before = self.others.get(root) orelse return;
        outer: for (before) |u| {
            for (now) |n| if (std.mem.eql(u8, u, n)) continue :outer;
            try self.publish(u, &.{});
        }
    }

    /// s's error, where it is, and where the root file led to it
    fn collect(self: *Server, a: Allocator, s: *lower.State, root: []const u8, root_uri: []const u8, by_file: anytype) !void {
        _ = self;
        const d = s.diag;
        // in macro-made code: the first call in a file stands in for it
        var at: ?SrcRef = if (d.at) |x| (if (x.src.* == .disk) x else null) else null;
        if (at == null) for (d.trace) |t| if (t.src.* == .disk) {
            at = t;
            break;
        };

        var related: std.ArrayList(Related) = .empty;
        // the trace as the command line prints it: what the compiler walked
        // through to get there, innermost first
        var trace: std.ArrayList(u8) = .empty;
        for (d.trace) |t| if (t.src.* == .disk) {
            try related.append(a, .{
                .location = .{ .uri = try pathToUri(a, t.src.disk.filename), .range = rangeOf(t) },
                .message = "called here",
            });
            const r = rangeOf(t);
            try trace.print(a, "\n  called at {s}:{d}:{d}", .{ t.src.disk.filename, r.start.line + 1, r.start.character + 1 });
        };

        const where = at orelse {
            const msg = try std.fmt.allocPrint(a, "{s}{s}", .{ d.msg, trace.items });
            try by_file.getPtr(root_uri).?.append(a, .{ .range = .{}, .message = msg, .relatedInformation = related.items });
            return;
        };
        const file = where.src.disk.filename;
        const where_r = rangeOf(where);
        const msg = try std.fmt.allocPrint(a, "{s}{s}", .{ d.msg, trace.items });
        try diagIn(a, by_file, root, root_uri, file, .{ .range = where_r, .message = msg, .relatedInformation = related.items });

        // every call the trace went through carries it too, wherever it is:
        // a macro's error shows where the macro was used, not only in it
        var seen: std.ArrayList(struct { f: []const u8, line: u32 }) = .empty;
        try seen.append(a, .{ .f = file, .line = where_r.start.line });
        outer: for (d.trace) |t| if (t.src.* == .disk) {
            const tf = t.src.disk.filename;
            const r = rangeOf(t);
            for (seen.items) |x| if (x.line == r.start.line and std.mem.eql(u8, x.f, tf)) continue :outer;
            try seen.append(a, .{ .f = tf, .line = r.start.line });
            const m = try std.fmt.allocPrint(a, "{s} (raised at {s}:{d}:{d})", .{ d.msg, file, where_r.start.line + 1, where_r.start.character + 1 });
            try diagIn(a, by_file, root, root_uri, tf, .{ .range = r, .message = m, .relatedInformation = related.items });
        };
    }

    /// d, on file's list: root's own uri for root, so it's the editor's document
    fn diagIn(a: Allocator, by_file: anytype, root: []const u8, root_uri: []const u8, file: []const u8, d: Diagnostic) !void {
        const u = if (std.mem.eql(u8, file, root)) root_uri else try pathToUri(a, file);
        const gop = try by_file.getOrPut(a, u);
        if (!gop.found_existing) gop.value_ptr.* = .empty;
        try gop.value_ptr.append(a, d);
    }

    /// a log, on its line if it's in root, or else on the line of root's
    /// that led to it
    fn logAt(a: Allocator, l: lower.Diag, root: []const u8, ds: *std.ArrayList(Diagnostic)) !void {
        const in_root = struct {
            fn f(r: SrcRef, path: []const u8) bool {
                return r.src.* == .disk and std.mem.eql(u8, r.src.disk.filename, path);
            }
        }.f;
        if (l.at) |at| if (in_root(at, root))
            return ds.append(a, .{ .range = rangeOf(at), .severity = 3, .source = "@log", .message = l.msg });
        for (l.trace) |t| if (in_root(t, root)) {
            const msg = if (l.at) |at| (if (at.src.* == .disk)
                try std.fmt.allocPrint(a, "{s} (from {s}:{d})", .{ l.msg, at.src.disk.filename, rangeOf(at).start.line + 1 })
            else
                l.msg) else l.msg;
            return ds.append(a, .{ .range = rangeOf(t), .severity = 3, .source = "@log", .message = msg });
        };
    }

    fn publish(self: *Server, uri: []const u8, ds: []const Diagnostic) !void {
        try self.send(.{ .jsonrpc = "2.0", .method = "textDocument/publishDiagnostics", .params = .{
            .uri = uri,
            .diagnostics = ds,
        } });
    }
};

const Pos = struct { line: u32 = 0, character: u32 = 0 };
const Range = struct { start: Pos = .{}, end: Pos = .{} };
const Related = struct { location: struct { uri: []const u8, range: Range }, message: []const u8 };
const Diagnostic = struct {
    range: Range,
    severity: u8 = 1,
    source: []const u8 = "cshl",
    message: []const u8,
    relatedInformation: []const Related = &.{},
};

fn rangeOf(r: SrcRef) Range {
    const text = r.src.bytes();
    return .{ .start = posAt(text, r.off), .end = posAt(text, r.off + r.len) };
}
/// line, and character in UTF-16 units as LSP counts them, of byte off
fn posAt(text: []const u8, off: u32) Pos {
    const end = @min(off, text.len);
    var p: Pos = .{};
    var i: usize = 0;
    while (i < end) : (i += 1) {
        const c = text[i];
        if (c == '\n') {
            p.line += 1;
            p.character = 0;
        } else if (c & 0xC0 != 0x80) {
            // a code point starts here: four bytes is two UTF-16 units
            p.character += if (c >= 0xF0) 2 else 1;
        }
    }
    return p;
}

/// the byte at p: the inverse of posAt
fn offsetAt(text: []const u8, p: Pos) u32 {
    var line: u32 = 0;
    var i: usize = 0;
    while (i < text.len and line < p.line) : (i += 1) {
        if (text[i] == '\n') line += 1;
    }
    var ch: u32 = 0;
    while (i < text.len and text[i] != '\n' and ch < p.character) : (i += 1) {
        const c = text[i];
        if (c & 0xC0 != 0x80) ch += if (c >= 0xF0) 2 else 1;
    }
    // past a code point's first byte, to its last
    while (i < text.len and text[i] & 0xC0 == 0x80) i += 1;
    return @intCast(i);
}

fn field(v: ?std.json.Value, name: []const u8) ?std.json.Value {
    const x = v orelse return null;
    if (x != .object) return null;
    return x.object.get(name);
}
fn int(v: ?std.json.Value) ?u32 {
    const x = v orelse return null;
    return if (x == .integer and x.integer >= 0) @intCast(x.integer) else null;
}
fn str(v: ?std.json.Value) ?[]const u8 {
    const x = v orelse return null;
    return if (x == .string) x.string else null;
}

/// file:///a%20b -> /a b, whole and resolved as the compiler keeps paths;
/// file:///D:/a (or file:///d%3A/a) -> D:\a on Windows; null for other schemes
fn uriToPath(a: Allocator, uri: []const u8) !?[]const u8 {
    const prefix = "file://";
    if (!std.mem.startsWith(u8, uri, prefix)) return null;
    const enc = uri[prefix.len..];
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    while (i < enc.len) : (i += 1) {
        if (enc[i] == '%' and i + 2 <= enc.len - 1) {
            if (std.fmt.parseInt(u8, enc[i + 1 .. i + 3], 16)) |b| {
                try out.append(a, b);
                i += 2;
                continue;
            } else |_| {}
        }
        try out.append(a, enc[i]);
    }
    var p: []const u8 = out.items;
    // /D:/a is the URI's path for the drive path D:/a
    if (p.len >= 3 and p[0] == '/' and std.ascii.isAlphabetic(p[1]) and p[2] == ':') p = p[1..];
    return try std.fs.path.resolve(a, &.{p});
}
/// the URI editors use: file:///D:/a for D:\a, so it names the same document
fn pathToUri(a: Allocator, path: []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.appendSlice(a, "file://");
    if (path.len >= 2 and std.ascii.isAlphabetic(path[0]) and path[1] == ':') {
        try out.print(a, "/{c}:", .{path[0]});
        for (path[2..]) |c| try uriChar(a, &out, c);
    } else for (path) |c| try uriChar(a, &out, c);
    return out.items;
}
fn uriChar(a: Allocator, out: *std.ArrayList(u8), c: u8) !void {
    if (c == '\\') {
        try out.append(a, '/');
    } else if (std.ascii.isAlphanumeric(c) or std.mem.indexOfScalar(u8, "/-._~", c) != null) {
        try out.append(a, c);
    } else try out.print(a, "%{X:0>2}", .{c});
}

test "uriToPath and pathToUri round-trip a Windows drive path" {
    var arena: std.heap.ArenaAllocator = .init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    if (@import("builtin").os.tag == .windows) {
        try std.testing.expectEqualStrings("D:\\git\\x y.cshl", (try uriToPath(a, "file:///D:/git/x%20y.cshl")).?);
        try std.testing.expectEqualStrings("d:\\git\\x", (try uriToPath(a, "file:///d%3A/git/x")).?);
        try std.testing.expectEqualStrings("file:///D:/git/x%20y.cshl", try pathToUri(a, "D:\\git\\x y.cshl"));
    } else {
        try std.testing.expectEqualStrings("/git/x y.cshl", (try uriToPath(a, "file:///git/x%20y.cshl")).?);
        try std.testing.expectEqualStrings("file:///git/x%20y.cshl", try pathToUri(a, "/git/x y.cshl"));
    }
}

pub fn main(init: std.process.Init) !void {
    const params = comptime clap.parseParamsComptime(
        \\-h, --help      Display this help and exit.
        \\--zig <path>    The zig whose `zig cc` reads C headers (default: zig).
        \\--stdio         Talk over stdin and stdout (what it does anyway).
        \\
    );
    const parsers = comptime .{ .path = clap.parsers.string };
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

    var in_buf: [1 << 16]u8 = undefined;
    var in = std.Io.File.stdin().reader(init.io, &in_buf);
    var out_buf: [1 << 16]u8 = undefined;
    var out = std.Io.File.stdout().writer(init.io, &out_buf);

    var server: Server = .{
        .gpa = init.gpa,
        .io = init.io,
        .zig = res.args.zig orelse "zig",
        .out = &out.interface,
    };
    defer server.deinit();
    const r = &in.interface;
    while (true) {
        // headers, then a blank line
        var len: ?usize = null;
        while (true) {
            const line = (try r.takeDelimiter('\n')) orelse return;
            const l = std.mem.trimEnd(u8, line, "\r");
            if (l.len == 0) break;
            const name = "Content-Length:";
            if (std.ascii.startsWithIgnoreCase(l, name))
                len = std.fmt.parseInt(usize, std.mem.trim(u8, l[name.len..], " "), 10) catch null;
        }
        const n = len orelse continue;
        var arena: std.heap.ArenaAllocator = .init(init.gpa);
        defer arena.deinit();
        const a = arena.allocator();
        const body = try r.readAllocAll(a, n);
        const msg = std.json.parseFromSliceLeaky(std.json.Value, a, body, .{}) catch continue;
        try server.handle(a, msg);
        // edits come in bursts: check once nothing more is waiting
        if (r.bufferedLen() == 0) try server.checkDirty();
    }
}
