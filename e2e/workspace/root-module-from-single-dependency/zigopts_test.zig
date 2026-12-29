const builtin = @import("builtin");
const std = @import("std");

test "zigopts of the target win over those of the root module" {
    try std.testing.expect(!builtin.single_threaded);
}
