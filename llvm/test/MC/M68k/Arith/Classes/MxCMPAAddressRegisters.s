; RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

; M68000 PRM 4-77: CMPA.L has An destination and accepts an An source EA.
; CHECK: cmpa.l %a0, %a1
; CHECK-SAME: encoding: [0xb3,0xc8]
cmpa.l %a0, %a1
; CHECK: cmpa.l %sp, %a0
; CHECK-SAME: encoding: [0xb1,0xcf]
cmpa.l %sp, %a0
; A data-register source is a control for CMPA's EA source field.
; CHECK: cmpa.l %d3, %sp
; CHECK-SAME: encoding: [0xbf,0xc3]
cmpa.l %d3, %sp
