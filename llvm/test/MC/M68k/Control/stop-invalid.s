; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s

; Absolute operands outside signed-or-unsigned 16-bit range remain rejected.
stop #65536
; CHECK: error: invalid operand for instruction
stop #-32769
; CHECK: error: invalid operand for instruction

; STOP accepts only an immediate word, not a register operand.
stop %d0
; CHECK: error: unexpected token parsing operands
