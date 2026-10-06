; RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

; M68000 PRM 4-81: source and destination are both postincrement An operands.
; CHECK: cmpm.b (%a0)+, (%a1)+
; CHECK-SAME: encoding: [0xb3,0x08]
cmpm.b (%a0)+, (%a1)+
; CHECK: cmpm.w (%a2)+, (%a3)+
; CHECK-SAME: encoding: [0xb7,0x4a]
cmpm.w (%a2)+, (%a3)+
; CHECK: cmpm.l (%sp)+, (%a0)+
; CHECK-SAME: encoding: [0xb1,0x8f]
cmpm.l (%sp)+, (%a0)+
