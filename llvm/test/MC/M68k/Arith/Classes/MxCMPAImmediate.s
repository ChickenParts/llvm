; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s

; M68000 Family PRM, CMPA: immediate source data is sign-extended to the
; address-register width; the long form has two immediate extension words.
; CHECK: cmpa.w #4660, %a2
; CHECK-SAME: encoding: [0xb4,0xfc,0x12,0x34]
cmpa.w #0x1234, %a2
; CHECK: cmpa.l #305419896, %a1
; CHECK-SAME: encoding: [0xb3,0xfc,0x12,0x34,0x56,0x78]
cmpa.l #0x12345678, %a1
