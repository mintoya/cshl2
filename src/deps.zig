//! Whether what zig cc made from some C is still what it would make: with
//! -MD -MF it writes a make rule naming every file the C read, headers
//! included. What it made is fresh while none of those changed after it.
const std = @import("std");

/// path was made after every file the rule at dep_path names but its first,
/// and they are all still there. The first is the C itself: the caller made
/// it and knows it's the same. false when path or the rule is missing
pub fn fresh(io: std.Io, a: std.mem.Allocator, path: []const u8, dep_path: []const u8) bool {
    const cwd = std.Io.Dir.cwd();
    const made = (cwd.statFile(io, path, .{}) catch return false).mtime;
    const rule = cwd.readFileAlloc(io, dep_path, a, .limited(1 << 24)) catch return false;
    var it = Prereqs{ .rest = targetEnd(rule) orelse return false };
    var name: std.ArrayList(u8) = .empty;
    var first = true;
    while (it.next(a, &name) catch return false) {
        if (first) {
            first = false;
            continue;
        }
        const st = cwd.statFile(io, name.items, .{}) catch return false;
        if (st.mtime.nanoseconds > made.nanoseconds) return false;
    }
    return !first;
}

/// what follows the rule's target: its colon is the first one followed by
/// space, so a Windows drive's colon in the target isn't it
fn targetEnd(rule: []const u8) ?[]const u8 {
    var k: usize = 0;
    while (std.mem.indexOfScalarPos(u8, rule, k, ':')) |c| : (k = c + 1) {
        if (c + 1 == rule.len or std.ascii.isWhitespace(rule[c + 1])) return rule[c + 1 ..];
    }
    return null;
}

/// the rule's prerequisites, unescaped: `\ ` is a space in a name, `$$` a
/// `$`, `\#` a `#`, and a backslash ending a line continues it
const Prereqs = struct {
    rest: []const u8,

    fn next(p: *Prereqs, a: std.mem.Allocator, name: *std.ArrayList(u8)) !bool {
        name.clearRetainingCapacity();
        const s = p.rest;
        var k: usize = 0;
        while (k < s.len) {
            const ch = s[k];
            if (ch == '\\' and k + 1 < s.len and (s[k + 1] == '\n' or s[k + 1] == '\r')) {
                k += if (s[k + 1] == '\r' and k + 2 < s.len and s[k + 2] == '\n') 3 else 2;
                if (name.items.len > 0) break;
            } else if (std.ascii.isWhitespace(ch)) {
                k += 1;
                if (name.items.len > 0) break;
            } else if (ch == '\\' and k + 1 < s.len and (s[k + 1] == ' ' or s[k + 1] == '#')) {
                try name.append(a, s[k + 1]);
                k += 2;
            } else if (ch == '$' and k + 1 < s.len and s[k + 1] == '$') {
                try name.append(a, '$');
                k += 2;
            } else {
                try name.append(a, ch);
                k += 1;
            }
        }
        p.rest = s[k..];
        return name.items.len > 0;
    }
};
