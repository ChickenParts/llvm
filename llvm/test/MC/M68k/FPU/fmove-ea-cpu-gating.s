; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding < %s 2>&1 | FileCheck %s --check-prefix=CPU

; FMOVE requires a 68881-compatible FPU feature.
; CPU: error: instruction requires a CPU feature not currently enabled
fmove.l %d0, %fp0
