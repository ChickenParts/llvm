; RUN: llc -mtriple=vax-unknown-elf -asm-verbose=false < %s | FileCheck %s

; i64 halves: add64 uses adwc; mul/div route to libcalls.

define i64 @add64(i64 %a, i64 %b) {
; CHECK-LABEL: add64:
; CHECK: adwc
entry:
  %v = add i64 %a, %b
  ret i64 %v
}

define i64 @mul64(i64 %a, i64 %b) {
; CHECK-LABEL: mul64:
; CHECK: calls
; CHECK: __muldi3
entry:
  %v = mul i64 %a, %b
  ret i64 %v
}
