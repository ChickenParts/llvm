; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s

; M68000 brief PC-index displacement is signed eight-bit; +128 cannot be
; truncated to the same byte pattern as -128.
jmp (128,%pc,%d0)

; CHECK: error: invalid operand for instruction
