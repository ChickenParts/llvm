; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s

; M68000 Family PRM, ADDQ/SUBQ: alterable memory destinations include d16(An).
; Keep the quick form and the displacement extension word in the native encoding.
; CHECK: subq.l #3, (4,%sp)
; CHECK-SAME: encoding: [0x57,0xaf,0x00,0x04]
subq.l #3, 4(%sp)
; CHECK: subq.l #8, (-4,%a3)
; CHECK-SAME: encoding: [0x51,0xab,0xff,0xfc]
subq.l #8, (-4,%a3)
