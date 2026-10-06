; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding < %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t
; RUN: llvm-objdump -d --mcpu=M68040 %t | FileCheck %s --check-prefix=DIS

; Encodings follow the EA-to-register and register-to-memory FMOVE formats in
; Motorola's M68000 Family Programmer's Reference Manual, §§5-75–5-79.
; Dn direct is valid only for B/W/L/S; the ROM uses L. The X/D register-direct
; forms are not valid. Postincrement is valid for loads and predecrement for
; stores.

; ENC: fmove.l %d3, %fp1
; ENC-SAME: encoding: [0xf2,0x03,0x40,0x80]
; DIS: fmove.l %d3, %fp1
fmove.l %d3, %fp1

; Single-precision format also permits Dn direct by the PRM EA table.
; ENC: fmove.s %d3, %fp1
; ENC-SAME: encoding: [0xf2,0x03,0x44,0x80]
; DIS: fmove.s %d3, %fp1
fmove.s %d3, %fp1

; ENC: fmove.l %fp1, %d4
; ENC-SAME: encoding: [0xf2,0x04,0x60,0x80]
; DIS: fmove.l %fp1, %d4
fmove.l %fp1, %d4

; ENC: fmove.s %fp1, %d4
; ENC-SAME: encoding: [0xf2,0x04,0x64,0x80]
; DIS: fmove.s %fp1, %d4
fmove.s %fp1, %d4

; The L immediate source occupies one full 32-bit immediate extension.
; ENC: fmove.l #32768, %fp0
; ENC-SAME: encoding: [0xf2,0x3c,0x40,0x00,0x00,0x00,0x80,0x00]
; DIS: fmove.l #32768, %fp0
fmove.l #32768, %fp0

; The same 32-bit immediate width is used for single-precision bit patterns.
; ENC: fmove.s #1065353216, %fp0
; ENC-SAME: encoding: [0xf2,0x3c,0x44,0x00,0x3f,0x80,0x00,0x00]
; DIS: fmove.s #1065353216, %fp0
fmove.s #0x3f800000, %fp0

; FP-to-EA uses memory data-alterable destinations. X transfers preserve the
; full extended value; the stack pointer update is encoded by the EA mode.
; ENC: fmove.l %fp1, -(%sp)
; ENC-SAME: encoding: [0xf2,0x27,0x60,0x80]
; DIS: fmove.l %fp1, -(%sp)
fmove.l %fp1, -(%sp)

; ENC: fmove.s %fp1, -(%sp)
; ENC-SAME: encoding: [0xf2,0x27,0x64,0x80]
; DIS: fmove.s %fp1, -(%sp)
fmove.s %fp1, -(%sp)

; ENC: fmove.d %fp1, -(%sp)
; ENC-SAME: encoding: [0xf2,0x27,0x74,0x80]
; DIS: fmove.d %fp1, -(%sp)
fmove.d %fp1, -(%sp)

; ENC: fmove.x %fp1, -(%sp)
; ENC-SAME: encoding: [0xf2,0x27,0x68,0x80]
; DIS: fmove.x %fp1, -(%sp)
fmove.x %fp1, -(%sp)

; EA-to-FP uses data addressing modes. These postincrement loads cover the
; four widths used by the historical ROM test. The X value occupies 12 bytes.
; ENC: fmove.l (%sp)+, %fp1
; ENC-SAME: encoding: [0xf2,0x1f,0x40,0x80]
; DIS: fmove.l (%sp)+, %fp1
fmove.l (%sp)+, %fp1

; ENC: fmove.s (%sp)+, %fp1
; ENC-SAME: encoding: [0xf2,0x1f,0x44,0x80]
; DIS: fmove.s (%sp)+, %fp1
fmove.s (%sp)+, %fp1

; ENC: fmove.d (%sp)+, %fp1
; ENC-SAME: encoding: [0xf2,0x1f,0x54,0x80]
; DIS: fmove.d (%sp)+, %fp1
fmove.d (%sp)+, %fp1

; ENC: fmove.x (%sp)+, %fp1
; ENC-SAME: encoding: [0xf2,0x1f,0x48,0x80]
; DIS: fmove.x (%sp)+, %fp1
fmove.x (%sp)+, %fp1
