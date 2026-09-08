; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O1 < %s | grep -v '\.cfi_' | FileCheck %s

; Four-word integer returns extend the established DX:AX i32 convention:
; word0=AX, word1=DX, word2=CX, word3=BX.

; CHECK-LABEL: ret64:
; CHECK-DAG: movw $1, %ax
; CHECK-DAG: movw $2, %dx
; CHECK-DAG: movw $3, %cx
; CHECK-DAG: movw $4, %bx
; CHECK-NOT: popw %bx
; CHECK: retw

define i64 @ret64() {
  ret i64 1125912791875585
}

declare i64 @external_ret64()

; CHECK-LABEL: call_ret64_high_word:
; CHECK: callw external_ret64
; CHECK: movw %bx, %ax
; CHECK: retw

define i16 @call_ret64_high_word() {
  %value = call i64 @external_ret64()
  %high = lshr i64 %value, 48
  %word = trunc i64 %high to i16
  ret i16 %word
}

; A passthrough must not save/restore BX around the return value.
; CHECK-LABEL: passthrough64:
; CHECK: callw external_ret64
; CHECK-NOT: popw %bx
; CHECK: retw

define i64 @passthrough64() {
  %value = call i64 @external_ret64()
  ret i64 %value
}
