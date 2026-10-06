; RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s

; An omitted base displacement in an indexed effective address means zero.
; CHECK:      move.l  (0,%a0,%d0), %a0
; CHECK-SAME: encoding: [0x20,0x70,0x08,0x00]
move.l (%a0,%d0.l), %a0

; Keep the explicit-zero form as the encoding reference for the omitted form.
; CHECK:      move.l  (0,%a0,%d0), %a0
; CHECK-SAME: encoding: [0x20,0x70,0x08,0x00]
move.l (0,%a0,%d0.l), %a0
