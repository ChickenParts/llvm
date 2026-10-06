; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s

; M68000 Family PRM, register shift/rotate format. The zero count field
; represents eight for an immediate count. ROX uses operation field 10.
; CHECK: roxr.b #1, %d0
; CHECK-SAME: encoding: [0xe2,0x10]
roxr.b #1, %d0
; CHECK: roxl.b #8, %d7
; CHECK-SAME: encoding: [0xe1,0x17]
roxl.b #8, %d7
; CHECK: roxr.l #1, %d3
; CHECK-SAME: encoding: [0xe2,0x93]
roxr.l #1, %d3
; CHECK: roxl.l #8, %d3
; CHECK-SAME: encoding: [0xe1,0x93]
roxl.l #8, %d3
