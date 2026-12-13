//! The compiler as a library. ccshl and cshl-lsp make a lower.State, run a
//! file with it, and read what it holds after: values, IR, the error
pub const ast = @import("ast.zig");
pub const parse = @import("parse.zig");
pub const lower = @import("lower.zig");
pub const cgen = @import("cgen.zig");
pub const fmt = @import("fmt.zig");
