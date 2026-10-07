; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s

; Source-format arithmetic requires an effective-address source, and the
; destination must remain an FPU data register.
fadd.s %fp0, %fp1
; CHECK: error: invalid operand for instruction
fadd.l #9, %d2
; CHECK: error: invalid operand for instruction

; This bounded batch supports D-register `.s` and immediate `.b/.w/.l`
; sources; other source addressing modes remain outside its MC surface.
fadd.b (%a0), %fp1
; CHECK: error: unexpected token parsing operands
