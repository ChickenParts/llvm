; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 < %s | FileCheck %s

; A zero materialization with dead flags can use the two-byte XOR idiom.
define i16 @zero_dead_flags() {
; CHECK-LABEL: zero_dead_flags:
; CHECK:       xorw %ax, %ax
; CHECK-NEXT:  retw
  ret i16 0
}
