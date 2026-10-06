; RUN: llvm-mc -triple=m68k -mcpu=M68010 -show-encoding %s | FileCheck %s

; M68010 provides SFC and DFC in both MOVEC directions.
; CHECK: movec %sfc, %d0
; CHECK-SAME: encoding: [0x4e,0x7a,0x00,0x00]
movec %sfc, %d0
; CHECK: movec %d0, %sfc
; CHECK-SAME: encoding: [0x4e,0x7b,0x00,0x00]
movec %d0, %sfc
; CHECK: movec %dfc, %a0
; CHECK-SAME: encoding: [0x4e,0x7a,0x80,0x01]
movec %dfc, %a0
; CHECK: movec %a0, %dfc
; CHECK-SAME: encoding: [0x4e,0x7b,0x80,0x01]
movec %a0, %dfc
