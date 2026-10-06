; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s

; Word and long index widths are both part of the original brief extension.
; CHECK:      move.l  %d0, (0,%a0,%d1.W)
; CHECK-SAME: encoding: [0x21,0x80,0x10,0x00]
move.l %d0, (0,%a0,%d1.w)
; CHECK:      move.l  %d0, (0,%a0,%d1)
; CHECK-SAME: encoding: [0x21,0x80,0x18,0x00]
move.l %d0, (0,%a0,%d1.l)
