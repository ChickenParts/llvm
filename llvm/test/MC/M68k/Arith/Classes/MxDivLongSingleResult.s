; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s

; DIV.L writes the quotient to Dq and remainder to Dr. Codegen's quotient-only
; form must encode Dr == Dq so it does not clobber an unrelated live register.
; CHECK: divs.l %d3, %d0
; CHECK-SAME: encoding: [0x4c,0x43,0x08,0x00]
divs.l %d3, %d0
; CHECK: divu.l %d3, %d0
; CHECK-SAME: encoding: [0x4c,0x43,0x00,0x00]
divu.l %d3, %d0

; CHECK: divs.l %d0, %d1
; CHECK-SAME: encoding: [0x4c,0x40,0x18,0x01]
divs.l %d0, %d1
; CHECK: divu.l %d0, %d1
; CHECK-SAME: encoding: [0x4c,0x40,0x10,0x01]
divu.l %d0, %d1

; CHECK: divs.l %d0, %d2
; CHECK-SAME: encoding: [0x4c,0x40,0x28,0x02]
divs.l %d0, %d2
; CHECK: divu.l %d0, %d2
; CHECK-SAME: encoding: [0x4c,0x40,0x20,0x02]
divu.l %d0, %d2

; CHECK: divs.l %d0, %d7
; CHECK-SAME: encoding: [0x4c,0x40,0x78,0x07]
divs.l %d0, %d7
; CHECK: divu.l %d0, %d7
; CHECK-SAME: encoding: [0x4c,0x40,0x70,0x07]
divu.l %d0, %d7
