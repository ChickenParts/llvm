; RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s

; NXP M68000 Family PRM 4-135--4-137: long MULS is a 68020+ operation.
; Dn and data-memory effective addresses are valid sources. A long product
; may be returned either to Dl or to the Dh:Dl pair.

; CHECK: muls.l (4,%a0), %d0
; CHECK-SAME: encoding: [0x4c,0x28,0x08,0x00,0x00,0x04]
muls.l 4(%a0), %d0

; CHECK: muls.l (4,%a0), %d1:%d0
; CHECK-SAME: encoding: [0x4c,0x28,0x0c,0x01,0x00,0x04]
muls.l 4(%a0), %d1:%d0

; CHECK: muls.l %d1, %d1:%d0
; CHECK-SAME: encoding: [0x4c,0x01,0x0c,0x01]
muls.l %d1, %d1:%d0

; CHECK: mulu.l (4,%a0), %d0
; CHECK-SAME: encoding: [0x4c,0x28,0x00,0x00,0x00,0x04]
mulu.l 4(%a0), %d0
