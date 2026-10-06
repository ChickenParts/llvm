; RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

; M68000 PRM 4-181: quick values are 1..7 in the field, with zero meaning 8.
; CHECK: addq.l #4, %d0
; CHECK-SAME: encoding: [0x58,0x80]
addq.l #4, %d0
; CHECK: addq.l #1, %d0
; CHECK-SAME: encoding: [0x52,0x80]
addq.l #1, %d0
; CHECK: addq.l #8, %d7
; CHECK-SAME: encoding: [0x50,0x87]
addq.l #8, %d7
; CHECK: subq.b #1, %d1
; CHECK-SAME: encoding: [0x53,0x01]
subq.b #1, %d1
; CHECK: subq.l #1, %d0
; CHECK-SAME: encoding: [0x53,0x80]
subq.l #1, %d0
; CHECK: subq.w #8, %d2
; CHECK-SAME: encoding: [0x51,0x42]
subq.w #8, %d2
; CHECK: subq.l #8, %d7
; CHECK-SAME: encoding: [0x51,0x87]
subq.l #8, %d7
; CHECK: subq.w #1, %a0
; CHECK-SAME: encoding: [0x53,0x48]
subq.w #1, %a0
; CHECK: subq.l #8, %sp
; CHECK-SAME: encoding: [0x51,0x8f]
subq.l #8, %sp
; CHECK: subq.l #8, (%a0)+
; CHECK-SAME: encoding: [0x51,0x98]
subq.l #8, (%a0)+
