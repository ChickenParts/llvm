; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU

; MOVEC was introduced with the M68010.
; CPU: instruction requires a CPU feature not currently enabled
movec %vbr, %d0
