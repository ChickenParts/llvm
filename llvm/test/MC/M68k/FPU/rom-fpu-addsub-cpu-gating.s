; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU

; Source-format FADD/FSUB require an 68881-compatible FPU.
; CPU: error: instruction requires a CPU feature not currently enabled
fadd.s %d2, %fp1
; CPU: error: instruction requires a CPU feature not currently enabled
fsub.b #5, %fp1
