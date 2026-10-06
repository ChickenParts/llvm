; RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s

; M68000 PRM 4-106: EXTB.L is the 020+ byte-to-long opmode (111).
; CHECK: extb.l %d0
; CHECK-SAME: encoding: [0x49,0xc0]
extb.l %d0
; CHECK: extb.l %d7
; CHECK-SAME: encoding: [0x49,0xc7]
extb.l %d7
