; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

; MULU's word-immediate form requires a data-register destination.
; ERR: error: invalid operand for instruction
mulu #5,%a0
