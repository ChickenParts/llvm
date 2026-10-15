; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC

; The historical unsuffixed MULU form is the 68000 word operation. GNU
; binutils' native mulu.w encoding is the independent byte oracle.
.set NMTREG, 5

; ENC: mulu.w #5, %d1
; ENC-SAME: encoding: [0xc2,0xfc,0x00,0x05]
mulu.w #5,%d1

; ENC: mulu #5, %d1
; ENC-SAME: encoding: [0xc2,0xfc,0x00,0x05]
mulu #NMTREG,d1
