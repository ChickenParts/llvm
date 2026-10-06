; RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

; M68000 PRM 4-192: TST reads its EA and updates condition codes.
; CHECK: tst.b %d0
; CHECK-SAME: encoding: [0x4a,0x00]
tst.b %d0
; CHECK: tst.w %d7
; CHECK-SAME: encoding: [0x4a,0x47]
tst.w %d7
; CHECK: tst.b (%a0)+
; CHECK-SAME: encoding: [0x4a,0x18]
tst.b (%a0)+
