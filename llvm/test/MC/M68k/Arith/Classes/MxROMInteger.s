; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o - | llvm-objdump -d --mcpu=M68040 - | FileCheck %s --check-prefix=DIS

.text

; GNU m68k binutils 2.45 reference encodings for the NeXT ROM forms.
; ENC: asl.l #4, %d1
; ENC-SAME: encoding: [0xe9,0x81]
asl.l #4, %d1

; ENC: mulu.w #5, %d1
; ENC-SAME: encoding: [0xc2,0xfc,0x00,0x05]
mulu.w #5, %d1

; The new immediate-pair parser must leave ordinary MULU.L register forms
; untouched.
; ENC: mulu.l %d1, %d0
; ENC-SAME: encoding: [0x4c,0x01,0x00,0x00]
mulu.l %d1, %d0

; ENC: mulu.l #409600, %d1:%d0
; ENC-SAME: encoding: [0x4c,0x3c,0x04,0x01,0x00,0x06,0x40,0x00]
mulu.l #409600, %d1:%d0

; Exercise both ends of the 3-bit Dq/Dr fields against GNU binutils 2.45.
; ENC: mulu.l #1, %d0:%d7
; ENC-SAME: encoding: [0x4c,0x3c,0x74,0x00,0x00,0x00,0x00,0x01]
mulu.l #1, %d0:%d7
; ENC: mulu.l #1, %d7:%d0
; ENC-SAME: encoding: [0x4c,0x3c,0x04,0x07,0x00,0x00,0x00,0x01]
mulu.l #1, %d7:%d0

; ENC: or.l #1, $2010000
; ENC-SAME: encoding: [0x00,0xb9,0x00,0x00,0x00,0x01,0x02,0x01,0x00,0x00]
or.l #1, 0x02010000

; ENC: and.l #-2, $2010004
; ENC-SAME: encoding: [0x02,0xb9,0xff,0xff,0xff,0xfe,0x02,0x01,0x00,0x04]
and.l #-2, 0x02010004

; ENC: and.w #128, $2010002
; ENC-SAME: encoding: [0x02,0x79,0x00,0x80,0x02,0x01,0x00,0x02]
and.w #128, 0x02010002
; ENC: or.b #8, $2010000
; ENC-SAME: encoding: [0x00,0x39,0x00,0x08,0x02,0x01,0x00,0x00]
or.b #8, 0x02010000

; ENC: or.w #1792, %sr
; ENC-SAME: encoding: [0x00,0x7c,0x07,0x00]
or.w #1792, %sr
; ENC: and.w #248, %sr
; ENC-SAME: encoding: [0x02,0x7c,0x00,0xf8]
and.w #248, %sr

; ENC: cmp.l $2010008, %d0
; ENC-SAME: encoding: [0xb0,0xb9,0x02,0x01,0x00,0x08]
cmp.l 0x02010008, %d0

; ENC: adda.w #132, %sp
; ENC-SAME: encoding: [0xde,0xfc,0x00,0x84]
adda.w #132, %sp

; ENC: cmpi.l #19088743, (%a0)+
; ENC-SAME: encoding: [0x0c,0x98,0x01,0x23,0x45,0x67]
cmpi.l #0x01234567, (%a0)+

; DIS: asl.l #4, %d1
; DIS: mulu #5, %d1
; DIS: mulu.l %d1, %d0
; DIS: mulu.l #409600, %d1:%d0
; DIS: mulu.l #1, %d0:%d7
; DIS: mulu.l #1, %d7:%d0
; DIS: or.l #1, $2010000
; DIS: and.l #4294967294, $2010004
; DIS: and.w #128, $2010002
; DIS: or.b #8, $2010000
; DIS: ori.w #1792, %sr
; DIS: andi.w #248, %sr
; DIS: cmp.l $2010008, %d0
; DIS: adda.w #132, %sp
; DIS: cmpi.l #19088743, (%a0)+
