; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs -filetype=obj < %s -o %t
; CHECK-LABEL: shift_left:
; CHECK: bicl3
; CHECK: extzv
; CHECK-LABEL: shift_right:
; CHECK: bicl3
; CHECK: extzv
; CHECK-LABEL: shift_signed:
; CHECK: bicl3
; CHECK: ashl
target triple = "vax-unknown-elf"
define i64 @shift_left(i64 %v, i32 %n) {
  %count = zext i32 %n to i64
  %result = shl i64 %v, %count
  ret i64 %result
}
define i64 @shift_right(i64 %v, i32 %n) {
  %count = zext i32 %n to i64
  %result = lshr i64 %v, %count
  ret i64 %result
}
define i64 @shift_signed(i64 %v, i32 %n) {
  %count = zext i32 %n to i64
  %result = ashr i64 %v, %count
  ret i64 %result
}
