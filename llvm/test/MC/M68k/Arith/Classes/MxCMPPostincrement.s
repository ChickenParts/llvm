; RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

; M68000 PRM 4-75: CMP byte postincrement source to data register.
; CHECK: cmp.b (%a1)+, %d0
; CHECK-SAME: encoding: [0xb0,0x19]
cmp.b (%a1)+, %d0
