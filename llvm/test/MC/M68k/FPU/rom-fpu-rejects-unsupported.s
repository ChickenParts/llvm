; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding < %s 2>&1 | FileCheck %s --check-prefix=CPU
; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding < %s 2>&1 | FileCheck %s --check-prefix=OPERAND

; CPU: instruction requires a CPU feature not currently enabled
fnop

; OPERAND: invalid operand for instruction
fmovem.x %d0, -(%sp)

; OPERAND: expected an 8-bit FPU register mask
fmovem.x #0x100, -(%sp)

; OPERAND: expected a nonempty 3-bit FPU control mask
fmovem.l #0, -(%sp)
