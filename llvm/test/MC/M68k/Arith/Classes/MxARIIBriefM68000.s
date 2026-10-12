; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s

; A normal brief indexed EA remains legal on the M68000 after full-format
; index-suppressed addressing is CPU-gated.
; CHECK: or.l #128, (4,%a5,%d0)
; CHECK-SAME: encoding: [0x00,0xb5,0x00,0x00,0x00,0x80,0x08,0x04]
or.l #128, (4,%a5,%d0)
