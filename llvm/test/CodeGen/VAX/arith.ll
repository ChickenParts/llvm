; RUN: llc -mtriple=vax-unknown-elf -asm-verbose=false -verify-machineinstrs < %s | FileCheck %s

; Variable integer arithmetic: add/sub/mul on stack-passed args.

define i32 @add32(i32 %x, i32 %y) {
; CHECK-LABEL: add32:
; CHECK: .short
; CHECK: addl3
entry:
  %a = add i32 %x, %y
  ret i32 %a
}

define i32 @sub32(i32 %x, i32 %y) {
; CHECK-LABEL: sub32:
; CHECK: subl3
entry:
  %a = sub i32 %x, %y
  ret i32 %a
}

define i32 @mul32(i32 %x, i32 %y) {
; CHECK-LABEL: mul32:
; CHECK: mull3
entry:
  %a = mul i32 %x, %y
  ret i32 %a
}

; CHECK-LABEL: or32:
; CHECK: bisl3
define i32 @or32(i32 %x, i32 %y) {
entry:
  %a = or i32 %x, %y
  ret i32 %a
}

; CHECK-LABEL: xor32:
; CHECK: xorl3
define i32 @xor32(i32 %x, i32 %y) {
entry:
  %a = xor i32 %x, %y
  ret i32 %a
}
