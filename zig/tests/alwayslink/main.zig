extern fn registered_value() c_int;

pub fn main() void {
    if (registered_value() != 7) @panic("expected the native constructor to run");
}

test "alwayslink keeps the native constructor" {
    if (registered_value() != 7) return error.ConstructorDidNotRun;
}
