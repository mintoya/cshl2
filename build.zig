const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const ir_preprocess = b.addSystemCommand(&.{ "zig", "cc", "-std=c23", "-fdefer-ts", "-Wno-pragma-once-outside-header", "-E", "-P" });
    ir_preprocess.addFileArg(b.path("src/ir.c"));
    ir_preprocess.addFileInput(b.path("src/ir_alloc.h"));
    ir_preprocess.addArg("-o");
    const ir_source = ir_preprocess.addOutputFileArg("ir-expanded.h");
    const ir_c = b.addTranslateC(.{
        .root_source_file = ir_source,
        .target = target,
        .optimize = optimize,
    });
    ir_c.addCFlags(&.{
        "-cflags",
        "-std=c23",
        "-fdefer-ts",
        "--",
    });
    const ir_module = ir_c.createModule();
    const install_header = b.addInstallFileWithDir(ir_source, .header, "ccshl_ir.h");
    b.step("ir-header", "Install the shared C instruction header").dependOn(&install_header.step);
    const ir_tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/ir.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "ir_c", .module = ir_module }},
    }) });
    const run_ir_tests = b.addRunArtifact(ir_tests);
    b.step("test-ir", "Test the C-derived instruction types").dependOn(&run_ir_tests.step);

    // C types (@c(type, X), an @opaqueType's layout and members) come from
    // Aro, the C frontend that comes with zig; without them the compiler
    // doesn't build Aro at all, so it doesn't follow Aro's or zig's API
    const c_types = b.option(bool, "c-types", "Read C's types through Aro (default: true)") orelse true;
    const options = b.addOptions();
    options.addOption(bool, "c_types", c_types);
    // the two modules Aro imports are what zig's own build gives it
    const aro_build = b.addOptions();
    aro_build.addOption(bool, "enable_tracy", false);
    aro_build.addOption(bool, "enable_tracy_allocation", false);
    aro_build.addOption(bool, "enable_tracy_callstack", false);
    aro_build.addOption(bool, "debug_allocations", false);
    const aro_defaults = b.addOptions();
    aro_defaults.addOption([]const u8, "linker", "ld");
    aro_defaults.addOption([]const u8, "sysroot", "");
    aro_defaults.addOption([]const u8, "rtlib", "compiler-rt");
    aro_defaults.addOption([]const u8, "unwindlib", "libgcc");
    aro_defaults.addOption([]const u8, "gcc_install_prefix", "");
    const aro = b.createModule(.{
        .root_source_file = b.graph.path(.zig_lib, "compiler/aro/aro.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "build_options", .module = aro_build.createModule() },
            .{ .name = "system_defaults", .module = aro_defaults.createModule() },
        },
    });

    const exe = b.addExecutable(.{
        .name = "ccshl",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "ir_c", .module = ir_module },
                .{ .name = "clap", .module = b.dependency("clap", .{}).module("clap") },
                .{ .name = "options", .module = options.createModule() },
            },
        }),
    });

    if (c_types) exe.root_module.addImport("aro", aro);
    exe.root_module.link_libc = true;

    b.installArtifact(exe);

    // the compiler as a library, for the tools around it
    const cshl = b.createModule(.{
        .root_source_file = b.path("src/cshl.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "ir_c", .module = ir_module },
            .{ .name = "options", .module = options.createModule() },
        },
    });
    if (c_types) cshl.addImport("aro", aro);
    cshl.link_libc = true;
    const lsp = b.addExecutable(.{
        .name = "cshl-lsp",
        .root_module = b.createModule(.{
            .root_source_file = b.path("lsp/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "cshl", .module = cshl },
                .{ .name = "clap", .module = b.dependency("clap", .{}).module("clap") },
            },
        }),
    });
    lsp.root_module.link_libc = true;
    const install_lsp = b.addInstallArtifact(lsp, .{});
    const lsp_step = b.step("lsp", "Build the language server");
    lsp_step.dependOn(&install_lsp.step);

    const run_step = b.step("run", "Run the app");

    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);

    run_cmd.step.dependOn(b.getInstallStep());

    run_cmd.addPassthruArgs();

    const mod_tests = b.addTest(.{
        .root_module = exe.root_module,
    });
    mod_tests.root_module.link_libc = true;

    const run_mod_tests = b.addRunArtifact(mod_tests);

    const exe_tests = b.addTest(.{
        .root_module = exe.root_module,
    });
    exe_tests.root_module.link_libc = true;

    const run_exe_tests = b.addRunArtifact(exe_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_ir_tests.step);
    test_step.dependOn(&run_mod_tests.step);
    test_step.dependOn(&run_exe_tests.step);

    const check_exe = b.addExecutable(.{ .name = "ccshl", .root_module = exe.root_module });
    const check_step = b.step("check", "Compile without installing (used by ZLS build-on-save)");
    check_step.dependOn(&check_exe.step);
    check_step.dependOn(&ir_tests.step);
    check_step.dependOn(&mod_tests.step);
}
