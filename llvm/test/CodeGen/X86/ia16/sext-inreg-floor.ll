; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=8086 -verify-machineinstrs -filetype=obj %s -o %t.obj
; RUN: llc -mtriple=ia16-pc-none-elf -mcpu=8086 %s -o - | FileCheck %s --implicit-check-not=movs
; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=80386 -verify-machineinstrs -filetype=obj %s -o %t.386.obj
; CHECK-LABEL: signed_low_byte:
; CHECK: cbtw
; CHECK: retw
define i16 @signed_low_byte(i16 %word) {
  %l = shl i16 %word, 8
  %r = ashr i16 %l, 8
  ret i16 %r
}
declare signext i8 @callee(i8 signext)
; CHECK-LABEL: signed_call:
; CHECK: callw callee
; CHECK: cbtw
; CHECK: retw
define i16 @signed_call(i8 %x) {
  %v = call signext i8 @callee(i8 signext %x)
  %r = sext i8 %v to i16
  ret i16 %r
}
