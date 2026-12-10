; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs -filetype=obj < %s -o %t

define i32 @and32(i32 %a, i32 %b) {
; CHECK-LABEL: and32:
; CHECK: mcoml
; CHECK: bicl3
  %v = and i32 %a, %b
  ret i32 %v
}

define i32 @logical_right(i32 %a, i32 %count) {
; CHECK-LABEL: logical_right:
; CHECK: bicl3 $-32, {{%r[0-9]+}}, [[COUNT:%r[0-9]+]]
; CHECK: subl3 [[COUNT]], {{%r[0-9]+}}, [[WIDTH:%r[0-9]+]]
; CHECK: extzv [[COUNT]], [[WIDTH]],
  %v = lshr i32 %a, %count
  ret i32 %v
}

define i32 @arithmetic_right(i32 %a, i32 %count) {
; CHECK-LABEL: arithmetic_right:
; CHECK: mnegl
; CHECK: ashl
  %v = ashr i32 %a, %count
  ret i32 %v
}
