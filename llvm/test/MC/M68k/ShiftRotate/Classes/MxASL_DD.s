; RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

; Register-count arithmetic shifts use the AS operation field, distinct from
; logical shifts, so the V flag retains ASL semantics.
; CHECK: asl.b %d0, %d1
; CHECK-SAME: encoding: [0xe1,0x21]
asl.b %d0, %d1
; CHECK: asl.w %d1, %d2
; CHECK-SAME: encoding: [0xe3,0x62]
asl.w %d1, %d2
; CHECK: asl.l %d2, %d3
; CHECK-SAME: encoding: [0xe5,0xa3]
asl.l %d2, %d3
