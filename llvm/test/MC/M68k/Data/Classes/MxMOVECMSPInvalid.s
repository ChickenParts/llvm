; RUN: not llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s 2>&1 \
; RUN:   | FileCheck %s --check-prefix=BAD

; MSP may only be paired with a 32-bit data or address register in MOVEC.
; BAD: error: invalid operand for instruction
movec %msp, %fp0
; BAD: error: unexpected token parsing operands
movec %d1, %msp.w

; MOVEC has no size suffix; a word transfer must not assemble.
; BAD: error: unexpected token parsing operands
movec.w %msp, %d1
