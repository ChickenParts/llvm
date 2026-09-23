; RUN: llc -mtriple=vax-unknown-elf -asm-verbose=false -verify-machineinstrs < %s | FileCheck %s

; i64 addition propagates carry explicitly; multiply uses the runtime helper.

define i64 @add64(i64 %a, i64 %b) {
; CHECK-LABEL: add64:
; CHECK: addl3
; CHECK: cmpl
; CHECK: bcc
; CHECK-NEXT: jmp
; CHECK: movl{{[[:space:]]+}}$0
; CHECK: movl{{[[:space:]]+}}$1
; CHECK: addl3
; CHECK: addl3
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
