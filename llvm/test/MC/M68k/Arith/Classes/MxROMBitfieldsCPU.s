; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=M68000
; RUN: not llvm-mc -triple=m68k -mcpu=M68010 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=M68010
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s --check-prefix=M68020

; Bit-field instructions were introduced on M68020.
; M68000-COUNT-2: error: instruction requires a CPU feature not currently enabled
; M68010-COUNT-2: error: instruction requires a CPU feature not currently enabled
; M68020: bfins %d0, (%a0){%d1:%d2}
; M68020-SAME: encoding: [0xef,0xd0,0x08,0x62]
; M68020: bfextu (%a0){%d0:%d1}, %d0
; M68020-SAME: encoding: [0xe9,0xd0,0x08,0x21]
bfins %d0, (%a0){%d1:%d2}
bfextu (%a0){%d0:%d1}, %d0
