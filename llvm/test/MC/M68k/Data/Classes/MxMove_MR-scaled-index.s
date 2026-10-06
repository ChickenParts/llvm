; RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
; RUN: llvm-objdump -d --mcpu=M68020 %t | FileCheck %s --check-prefix=DIS

; The brief extension carries index width in bit 11 and scale in bits 10:9.
; Long is printed without a suffix, so check that .W remains visible and that
; every width and scale combination has its documented encoding.
; CHECK:      move.l  %d0, (0,%a0,%d1.W)
; CHECK-SAME: encoding: [0x21,0x80,0x10,0x00]
move.l %d0, (0,%a0,%d1.w)
; CHECK:      move.l  %d0, (0,%a0,%d1)
; CHECK-SAME: encoding: [0x21,0x80,0x18,0x00]
move.l %d0, (0,%a0,%d1.l)
; CHECK:      move.l  %d0, (0,%a0,%d1.W*2)
; CHECK-SAME: encoding: [0x21,0x80,0x12,0x00]
move.l %d0, (0,%a0,%d1.w*2)
; CHECK:      move.l  %d0, (0,%a0,%d1*2)
; CHECK-SAME: encoding: [0x21,0x80,0x1a,0x00]
move.l %d0, (0,%a0,%d1.l*2)
; CHECK:      move.l  %d0, (0,%a0,%d1.W*4)
; CHECK-SAME: encoding: [0x21,0x80,0x14,0x00]
move.l %d0, (0,%a0,%d1.w*4)
; CHECK:      move.l  %d0, (0,%a0,%d1*4)
; CHECK-SAME: encoding: [0x21,0x80,0x1c,0x00]
move.l %d0, (0,%a0,%d1.l*4)
; CHECK:      move.l  %d0, (0,%a0,%d1.W*8)
; CHECK-SAME: encoding: [0x21,0x80,0x16,0x00]
move.l %d0, (0,%a0,%d1.w*8)
; CHECK:      move.l  %d0, (0,%a0,%d1*8)
; CHECK-SAME: encoding: [0x21,0x80,0x1e,0x00]
move.l %d0, (0,%a0,%d1.l*8)

; Disassembly must retain the same W/L and scale bits encoded above.
; DIS: move.l %d0, (0,%a0,%d1.W)
; DIS: move.l %d0, (0,%a0,%d1)
; DIS: move.l %d0, (0,%a0,%d1.W*2)
; DIS: move.l %d0, (0,%a0,%d1*2)
; DIS: move.l %d0, (0,%a0,%d1.W*4)
; DIS: move.l %d0, (0,%a0,%d1*4)
; DIS: move.l %d0, (0,%a0,%d1.W*8)
; DIS: move.l %d0, (0,%a0,%d1*8)
