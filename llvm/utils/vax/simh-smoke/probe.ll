target triple = "vax-unknown-none"
define i32 @subtract(i32 %a, i32 %b) {
  %r = sub i32 %a, %b
  ret i32 %r
}
define i32 @callee(i32 %a, i32 %b) {
  %r = add i32 %a, %b
  ret i32 %r
}
define i32 @twocalls(i32 %a) {
  %b = call i32 @callee(i32 %a, i32 7)
  %c = call i32 @callee(i32 %b, i32 9)
  %d = add i32 %c, %a
  ret i32 %d
}
define i32 @indirect(ptr %f, i32 %a, i32 %b) {
  %r = call i32 %f(i32 %a, i32 %b)
  ret i32 %r
}
define i32 @memory(ptr %p) {
  %a = load i32, ptr %p
  %b = add i32 %a, 17
  store i32 %b, ptr %p
  ret i32 %b
}
