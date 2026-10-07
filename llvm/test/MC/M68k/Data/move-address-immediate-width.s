; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding < %s | FileCheck %s

; MOVE.W to an address register sign-extends its immediate; materializing the
; same positive value requires the full-width MOVE.L form.
; CHECK: move.w #51674, %a0
; CHECK-SAME: encoding: [0x30,0x7c,0xc9,0xda]
move.w #51674, %a0
; CHECK: move.l #51674, %a1
; CHECK-SAME: encoding: [0x22,0x7c,0x00,0x00,0xc9,0xda]
move.l #51674, %a1
