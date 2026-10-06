; RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

; M68000 PRM 4-77: SUBA.W immediate uses opmode 011 and a word extension.
; CHECK: suba.w #1, %a0
; CHECK-SAME: encoding: [0x90,0xfc,0x00,0x01]
suba.w #1, %a0
