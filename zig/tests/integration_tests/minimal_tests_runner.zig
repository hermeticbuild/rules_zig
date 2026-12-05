const builtin = @import("builtin");
const std = @import("std");
const integration_testing = @import("integration_testing");
const BitContext = integration_testing.BitContext;

test "zig_test passes" {
    const ctx = try BitContext.init();
    defer ctx.deinit();

    const result = try ctx.exec_bazel(.{
        .argv = &[_][]const u8{ "test", "//:test" },
    });
    defer result.deinit();

    try std.testing.expect(result.success);
}

test "rules_zig does not pull aspect_bazel_lib into consumer module graphs" {
    const ctx = try BitContext.init();
    defer ctx.deinit();

    const result = try ctx.exec_bazel(.{
        .argv = &[_][]const u8{ "mod", "graph" },
    });
    defer result.deinit();

    try std.testing.expect(result.success);
    // bazel_lib supersedes aspect_bazel_lib; depending on the latter costs
    // consumers its extra modules and repositories.
    if (std.mem.indexOf(u8, result.stdout, "aspect_bazel_lib@") != null) {
        std.debug.print("\n{s}\n", .{result.stdout});
        return error.UnexpectedAspectBazelLib;
    }
}
