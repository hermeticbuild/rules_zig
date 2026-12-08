const std = @import("std");
const integration_testing = @import("integration_testing");
const BitContext = integration_testing.BitContext;

test "Zig distribution is served from the repository contents cache" {
    const ctx = try BitContext.init();
    defer ctx.deinit();

    var env = try integration_testing.currentEnvMap(std.testing.allocator);
    defer env.deinit();
    const tmpdir = env.get("TEST_TMPDIR") orelse return error.EnvironmentVariableNotFound;

    // Bazel rejects a contents cache inside the main repository.
    const cache_flag = try std.fmt.allocPrint(std.testing.allocator, "--repo_contents_cache={s}/contents_cache", .{tmpdir});
    defer std.testing.allocator.free(cache_flag);

    // The first build fetches the SDK and stores it in the contents cache.
    const first = try ctx.exec_bazel(.{ .argv = &[_][]const u8{ "build", "//:test", cache_flag } });
    defer first.deinit();
    try std.testing.expect(first.success);

    // A new output base must not fetch the SDK again.
    const expunge = try ctx.exec_bazel(.{ .argv = &[_][]const u8{ "clean", "--expunge" } });
    defer expunge.deinit();
    try std.testing.expect(expunge.success);

    const second = try ctx.exec_bazel(.{
        .argv = &[_][]const u8{ "build", "//:test", cache_flag, "--repository_cache=", "--experimental_remote_downloader=", "--build_event_json_file=bes.json" },
    });
    defer second.deinit();
    try std.testing.expect(second.success);

    const bes = try ctx.readWorkspaceFileAlloc("bes.json", 4 * 1024 * 1024);
    defer std.testing.allocator.free(bes);
    try std.testing.expect(std.mem.indexOf(u8, bes, "\"fetch\"") == null);
}
