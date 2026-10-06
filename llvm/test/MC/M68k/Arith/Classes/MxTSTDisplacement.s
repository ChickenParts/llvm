; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s

; M68000 Family PRM, TST: byte-sized data-alterable memory operands use the
; effective-address field followed by its 16-bit displacement.
; CHECK: tst.b (4,%a0)
; CHECK-SAME: encoding: [0x4a,0x28,0x00,0x04]
tst.b 4(%a0)
; CHECK: tst.b (-2,%sp)
; CHECK-SAME: encoding: [0x4a,0x2f,0xff,0xfe]
tst.b (-2,%sp)
