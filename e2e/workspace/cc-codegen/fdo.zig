const std = @import("std");

export fn zigProbeStep(value: u32) u32 {
    if (value % 17 == 0) return value / 17;
    return value *% 5 +% 1;
}

pub fn main() !void {
    var value: u32 = 19;
    for (0..4096) |_| value = @call(.never_inline, zigProbeStep, .{value});
    if (value == 0) return error.UnexpectedResult;
    std.debug.print("zigProbeStep checksum {d}\n", .{value});
}
