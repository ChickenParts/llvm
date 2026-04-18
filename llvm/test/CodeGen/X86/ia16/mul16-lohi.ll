; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 < %s | FileCheck %s

; Positive test: explicit 16x16->32 multiply must lower to MUL r/m16
; (mulw), producing DX:AX.

; CHECK-LABEL: umul_lohi_16:
; CHECK: mulw
; CHECK: retw

define i32 @umul_lohi_16(i16 %a, i16 %b) {
  %ax = zext i16 %a to i32
  %bx = zext i16 %b to i32
  %m  = mul i32 %ax, %bx
  ret i32 %m
}
