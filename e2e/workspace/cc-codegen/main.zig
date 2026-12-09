const math = @import("math.zig");

pub fn main() void {
    if (math.zig_add(19, 23) != 42) @panic("C dependency failed");
    if (math.wide_div(@as(i128, 1) << 90, 3) != @divTrunc(@as(i128, 1) << 90, 3)) @panic("runtime division failed");
    if (math.big_stack(41) != 42) @panic("stack probe failed");
}
