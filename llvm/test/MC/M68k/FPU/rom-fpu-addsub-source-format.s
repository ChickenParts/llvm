; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ASM
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.o
; RUN: llvm-objdump -d --mcpu=M68040 %t.o | FileCheck %s --check-prefix=DIS

; The `.s` here selects the source format; it does not select FSADD's
; forced-single result rounding mode.
; ASM: fadd.s %d2, %fp1
; ASM-SAME: encoding: [0xf2,0x02,0x44,0xa2]
fadd.s %d2, %fp1

; ASM: fadd.b #5, %fp1
; ASM-SAME: encoding: [0xf2,0x3c,0x58,0xa2,0x00,0x05]
fadd.b #5, %fp1

; ASM: fadd.w #7, %fp1
; ASM-SAME: encoding: [0xf2,0x3c,0x50,0xa2,0x00,0x07]
fadd.w #7, %fp1

; ASM: fadd.l #9, %fp1
; ASM-SAME: encoding: [0xf2,0x3c,0x40,0xa2,0x00,0x00,0x00,0x09]
fadd.l #9, %fp1

; ASM: fsub.l #9, %fp1
; ASM-SAME: encoding: [0xf2,0x3c,0x40,0xa8,0x00,0x00,0x00,0x09]
fsub.l #9, %fp1

; ASM: fsub.w #7, %fp1
; ASM-SAME: encoding: [0xf2,0x3c,0x50,0xa8,0x00,0x07]
fsub.w #7, %fp1

; ASM: fsub.b #5, %fp1
; ASM-SAME: encoding: [0xf2,0x3c,0x58,0xa8,0x00,0x05]
fsub.b #5, %fp1

; ASM: fsub.s %d2, %fp1
; ASM-SAME: encoding: [0xf2,0x02,0x44,0xa8]
fsub.s %d2, %fp1

; ASM: fadd.b #1, %fp0
; ASM-SAME: encoding: [0xf2,0x3c,0x58,0x22,0x00,0x01]
fadd.b #1, %fp0

; Only the low-order byte of a byte immediate carries operand data; the high
; byte of its extension word is ignored by the architecture. GNU as sign-fills
; it for negative literals, while this encoder uses canonical zero padding.
; ASM: fadd.b #-128, %fp4
; ASM-SAME: encoding: [0xf2,0x3c,0x5a,0x22,0x00,0x80]
fadd.b #-128, %fp4

; ASM: fadd.b #127, %fp5
; ASM-SAME: encoding: [0xf2,0x3c,0x5a,0xa2,0x00,0x7f]
fadd.b #127, %fp5

; #128 is accepted by GNU as and encodes the same byte value as #-128.
; ASM: fadd.b #128, %fp0
; ASM-SAME: encoding: [0xf2,0x3c,0x58,0x22,0x00,0x80]
fadd.b #128, %fp0

; ASM: fadd.s %d7, %fp7
; ASM-SAME: encoding: [0xf2,0x07,0x47,0xa2]
fadd.s %d7, %fp7

; ASM: fsub.s %d0, %fp0
; ASM-SAME: encoding: [0xf2,0x00,0x44,0x28]
fsub.s %d0, %fp0

; DIS: fadd.s %d2, %fp1
; DIS: fadd.b #5, %fp1
; DIS: fadd.w #7, %fp1
; DIS: fadd.l #9, %fp1
; DIS: fsub.l #9, %fp1
; DIS: fsub.w #7, %fp1
; DIS: fsub.b #5, %fp1
; DIS: fsub.s %d2, %fp1
; DIS: fadd.b #1, %fp0
; DIS: fadd.b #128, %fp4
; DIS: fadd.b #127, %fp5
; DIS: fadd.b #128, %fp0
; DIS: fadd.s %d7, %fp7
; DIS: fsub.s %d0, %fp0
