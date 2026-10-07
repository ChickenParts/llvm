; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=M68000
; RUN: llvm-mc -triple=m68k -mcpu=M68010 -show-encoding %s | FileCheck %s --check-prefix=M68010

; MOVES first appears on the M68010 and is privileged at runtime.
; M68000: error: instruction requires a CPU feature not currently enabled
; M68010: moves.l (%a0), %d0
; M68010-SAME: encoding: [0x0e,0x90,0x00,0x00]
moves.l (%a0), %d0
