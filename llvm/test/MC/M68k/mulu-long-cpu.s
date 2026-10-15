; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s --check-prefix=ENC

; Explicit long multiply remains a 68020 operation with a register pair.
; CPU: error: instruction requires a CPU feature not currently enabled
; ENC: mulu.l #1, %d1:%d0
; ENC-SAME: encoding: [0x4c,0x3c,0x04,0x01,0x00,0x00,0x00,0x01]
mulu.l #1,%d1:%d0
