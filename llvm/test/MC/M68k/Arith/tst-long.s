; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s

; M68000 PRM 4-192: TST supports data-register and memory-alterable EAs.
; Long-size support is needed by the original NeXT syscall sources.
; CHECK: tst.l %d1
; CHECK-SAME: encoding: [0x4a,0x81]
tst.l %d1
; CHECK: tst.l (%a1)+
; CHECK-SAME: encoding: [0x4a,0x99]
tst.l (%a1)+
; CHECK: tst.l (4,%sp)
; CHECK-SAME: encoding: [0x4a,0xaf,0x00,0x04]
tst.l 4(%sp)
; CHECK: tst.l (%a0)
; CHECK-SAME: encoding: [0x4a,0x90]
tst.l (%a0)
; CHECK: tst.l -(%a2)
; CHECK-SAME: encoding: [0x4a,0xa2]
tst.l -(%a2)
; CHECK: tst.l (0,%a0,%d0)
; CHECK-SAME: encoding: [0x4a,0xb0,0x08,0x00]
tst.l 0(%a0,%d0)
; CHECK: tst.l $12345678
; CHECK-SAME: encoding: [0x4a,0xb9,0x12,0x34,0x56,0x78]
tst.l 0x12345678
