const std = @import("std");

test "load a shared library from an executable linked with Zig's new linker" {
    var plugin = try std.DynLib.open("configure-incremental/libplugin.so");
    defer plugin.close();

    const answer = plugin.lookup(*const fn () callconv(.c) u32, "answer") orelse return error.MissingAnswer;
    try std.testing.expectEqual(42, answer());
}
