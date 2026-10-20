; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 < %s | FileCheck --check-prefix=CALL %s

; A zero materialization with dead flags can use the two-byte XOR idiom.
define i16 @zero_dead_flags() {
; CHECK-LABEL: zero_dead_flags:
; CHECK:       xorw %ax, %ax
; CHECK-NEXT:  retw
  ret i16 0
}

; Memory zero stores retain the immediate move.
define void @zero_memory(ptr %p) {
; CHECK-LABEL: zero_memory:
; CHECK:       movw $0, (
; CHECK:       retw
  store volatile i16 0, ptr %p
  ret void
}

declare i16 @use3(i16, i16, i16)

; The call-frame optimization materializes 8086 stack arguments in registers.
; Its zero constant must use the same dead-flags-aware pseudo as other zeros.
define i16 @zero_call_args(i16 %a) #0 {
; CALL-LABEL: zero_call_args:
; CALL-NOT:   movw $0
; CALL:       xorw %ax, %ax
; CALL-NEXT:  pushw %ax
; CALL-NEXT:  pushw %ax
; CALL-NEXT:  pushw 4(%bp)
; CALL-NEXT:  callw use3
  %r = call i16 @use3(i16 %a, i16 0, i16 0)
  ret i16 %r
}

attributes #0 = { minsize optsize }
