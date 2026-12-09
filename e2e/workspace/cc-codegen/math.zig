const std = @import("std");

extern fn c_add(u32, u32) u32;

pub export fn zig_add(a: u32, b: u32) u32 {
    return c_add(a, b);
}

pub export fn wide_div(a: i128, b: i128) i128 {
    return @divTrunc(a, b);
}

pub export fn big_stack(n: u8) u8 {
    var buffer: [32768]u8 = undefined;
    // Keep the full allocation so optimized builds exercise stack checking.
    std.mem.doNotOptimizeAway(&buffer);
    const ptr: *volatile [32768]u8 = &buffer;
    ptr[0] = 1;
    ptr[32767] = n;
    return ptr[0] + ptr[32767];
}

test "C dependency, runtime division and stack probe" {
    try std.testing.expectEqual(@as(u32, 42), zig_add(19, 23));
    try std.testing.expectEqual(@divTrunc(@as(i128, 1) << 90, 3), wide_div(@as(i128, 1) << 90, 3));
    try std.testing.expectEqual(@as(u8, 42), big_stack(41));
}
