; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs -filetype=obj < %s -o %t

; DIVL3 takes divisor before dividend, matching GNU VAX code generation.
define i32 @sdiv32(i32 %a, i32 %b) {
; CHECK-LABEL: sdiv32:
; CHECK-NOT: calls
; CHECK: movl 4(%ap), [[SDIVA:%r[0-9]+]]
; CHECK: movl 8(%ap), [[SDIVB:%r[0-9]+]]
; CHECK: divl3 [[SDIVB]], [[SDIVA]],
; CHECK-NOT: calls
; CHECK-NOT: __divsi3
; CHECK-NOT: calls
; CHECK: ret
  %q = sdiv i32 %a, %b
  ret i32 %q
}

define i32 @srem32(i32 %a, i32 %b) {
; CHECK-LABEL: srem32:
; CHECK-NOT: calls
; CHECK: movl 4(%ap), [[SREMA:%r[0-9]+]]
; CHECK: movl 8(%ap), [[SREMB:%r[0-9]+]]
; CHECK: divl3 [[SREMB]], [[SREMA]],
; CHECK: mull
; CHECK: subl
; CHECK-NOT: __modsi3
; CHECK-NOT: calls
; CHECK: ret
  %r = srem i32 %a, %b
  ret i32 %r
}

define i32 @udiv32(i32 %a, i32 %b) {
; CHECK-LABEL: udiv32:
; CHECK-NOT: calls
; CHECK: divl3
; CHECK-NOT: __udivsi3
; CHECK-NOT: calls
; CHECK: ret
  %q = udiv i32 %a, %b
  ret i32 %q
}

define i32 @urem32(i32 %a, i32 %b) {
; CHECK-LABEL: urem32:
; CHECK-NOT: calls
; CHECK: divl3
; CHECK-NOT: __umodsi3
; CHECK-NOT: calls
; CHECK: ret
  %r = urem i32 %a, %b
  ret i32 %r
}
