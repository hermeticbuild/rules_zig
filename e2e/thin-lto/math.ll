declare i32 @cpp_scale(i32)

define i32 @zig_eval(i32 %value) {
  %scaled = call i32 @cpp_scale(i32 %value)
  %sum = add i32 %scaled, %value
  %result = add i32 %sum, 10
  ret i32 %result
}
