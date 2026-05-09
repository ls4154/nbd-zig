const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const mod = b.addModule("nbd", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
    });

    const server_exe = b.addExecutable(.{
        .name = "nbd-server",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/nbd-server.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "nbd", .module = mod },
            },
        }),
    });

    b.installArtifact(server_exe);

    const run_step = b.step("run", "Run nbd-server");

    const run_cmd = b.addRunArtifact(server_exe);
    run_step.dependOn(&run_cmd.step);

    run_cmd.step.dependOn(b.getInstallStep());

    if (b.args) |args| {
        run_cmd.addArgs(args);
    }

    const mod_tests = b.addTest(.{
        .root_module = mod,
    });

    const run_mod_tests = b.addRunArtifact(mod_tests);

    const exe_tests = b.addTest(.{
        .root_module = server_exe.root_module,
    });

    const run_exe_tests = b.addRunArtifact(exe_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_mod_tests.step);
    test_step.dependOn(&run_exe_tests.step);
}
