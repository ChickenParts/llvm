; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s

; An explicit absolute-long address must fit in the 32-bit address field.
; CHECK-COUNT-2: error: invalid operand for instruction
add.l 0x100000000:l, %d0
add.l -0x80000001:l, %d0
