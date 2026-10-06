; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=M00
; RUN: not llvm-mc -triple=m68k -mcpu=M68010 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=M10

; SFC/DFC were added by M68010; CACR was added by M68020.
; M00: instruction requires a CPU feature not currently enabled
; M10: instruction requires a CPU feature not currently enabled
movec %sfc, %d0
movec %cacr, %d0
