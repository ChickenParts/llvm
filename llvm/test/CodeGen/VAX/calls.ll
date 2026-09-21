; RUN: llc -mtriple=vax-unknown-elf -asm-verbose=false -verify-machineinstrs < %s | FileCheck %s

; Calls: direct, indirect, many args, varargs, entry mask + ret.

declare i32 @callee(i32, i32)

define i32 @direct(i32 %x, i32 %y) {
; CHECK-LABEL: direct:
; CHECK: calls
; CHECK: ret
entry:
  %v = call i32 @callee(i32 %x, i32 %y)
  ret i32 %v
}

define i32 @indirect(ptr %f, i32 %x, i32 %y) {
; CHECK-LABEL: indirect:
; CHECK: calls
entry:
  %v = call i32 %f(i32 %x, i32 %y)
  ret i32 %v
}

define i32 @many(i32 %a, i32 %b, i32 %c, i32 %d, i32 %e, i32 %f, i32 %g, i32 %h) {
; CHECK-LABEL: many:
; CHECK: .short
; CHECK: ret
entry:
  %s1 = add i32 %a, %b
  %s2 = add i32 %s1, %c
  %s3 = add i32 %s2, %d
  %s4 = add i32 %s3, %e
  %s5 = add i32 %s4, %f
  %s6 = add i32 %s5, %g
  %s7 = add i32 %s6, %h
  ret i32 %s7
}

declare i32 @vg(ptr, ...)

define i32 @vcall() {
; CHECK-LABEL: vcall:
; CHECK: calls
entry:
  %v = call i32 (ptr, ...) @vg(ptr null, i32 42)
  ret i32 %v
}
