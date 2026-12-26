const std = @import("std");

extern fn add(c_int, c_int) c_int;

test "links against a cc_library of object files" {
    try std.testing.expectEqual(@as(c_int, 3), add(1, 2));
}
