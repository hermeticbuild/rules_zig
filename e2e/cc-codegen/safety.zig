pub fn main() void {
    var value: u8 = 255;
    increment(&value);
}

// Keep a source frame in optimized builds: an inlined main can be attributed
// to std.start by both Zig's and Clang's LLVM pipelines.
noinline fn increment(ptr: *volatile u8) void {
    ptr.* = ptr.* + 1;
}
