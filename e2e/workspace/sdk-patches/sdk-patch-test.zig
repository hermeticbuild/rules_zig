const std = @import("std");

test "the patched Zig SDK std library is used" {
    try std.testing.expect(std.rules_zig_sdk_patch);
}
