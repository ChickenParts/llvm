; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding < %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t
; RUN: llvm-objdump -d --mcpu=M68040 %t | FileCheck %s --check-prefix=DIS

; Expected words below are derived from the Motorola M68000 Family
; Programmer's Reference Manual instruction formats. FMOVEM data masks are
; reversed for predecrement because those transfers run FP7 through FP0.

; ENC: fmovem.x %fp0-%fp7, -(%sp)
; ENC-SAME: encoding: [0xf2,0x27,0xe0,0xff]
; DIS: fmovem.x %fp0-%fp7, -(%sp)
fmovem.x %fp0-%fp7, -(%sp)

; ENC: fmovem.x (%sp)+, %fp0-%fp7
; ENC-SAME: encoding: [0xf2,0x1f,0xd0,0xff]
; DIS: fmovem.x (%sp)+, %fp0-%fp7
fmovem.x (%sp)+, %fp0-%fp7

; A partial mask distinguishes register order and bit reversal.
; ENC: fmovem.x %fp0/%fp3, -(%a2)
; ENC-SAME: encoding: [0xf2,0x22,0xe0,0x09]
; DIS: fmovem.x %fp0/%fp3, -(%a2)
fmovem.x %fp0/%fp3, -(%a2)

; Postincrement mask order is FP0 through FP7, opposite to predecrement.
; ENC: fmovem.x (%a2)+, %fp0/%fp3
; ENC-SAME: encoding: [0xf2,0x1a,0xd0,0x90]
; DIS: fmovem.x (%a2)+, %fp0/%fp3
fmovem.x (%a2)+, %fp0/%fp3

; The original POTUtils unit uses immediate mask syntax.
; ENC: fmovem.x %fp0-%fp7, -(%sp)
; ENC-SAME: encoding: [0xf2,0x27,0xe0,0xff]
fmovem.x #0xff, -(%sp)

; ENC: fmovem.x (%sp)+, %fp0-%fp7
; ENC-SAME: encoding: [0xf2,0x1f,0xd0,0xff]
fmovem.x (%sp)+, #0xff

; Control mask bits are FPCR=bit 2, FPSR=bit 1, and FPIAR=bit 0.
; ENC: fmovem.l %fpcr/%fpsr/%fpiar, -(%sp)
; ENC-SAME: encoding: [0xf2,0x27,0xbc,0x00]
; DIS: fmovem.l %fpcr/%fpsr/%fpiar, -(%sp)
fmovem.l %fpcr/%fpsr/%fpiar, -(%sp)

; ENC: fmovem.l (%sp)+, %fpcr/%fpsr/%fpiar
; ENC-SAME: encoding: [0xf2,0x1f,0x9c,0x00]
; DIS: fmovem.l (%sp)+, %fpcr/%fpsr/%fpiar
fmovem.l (%sp)+, %fpcr/%fpsr/%fpiar

; FPCR is bit 2 and FPIAR is bit 0 in the control-register mask.
; ENC: fmovem.l %fpcr/%fpiar, -(%a3)
; ENC-SAME: encoding: [0xf2,0x23,0xb4,0x00]
; DIS: fmovem.l %fpcr/%fpiar, -(%a3)
fmovem.l %fpcr/%fpiar, -(%a3)
; ENC: fmovem.l (%a3)+, %fpcr/%fpiar
; ENC-SAME: encoding: [0xf2,0x1b,0x94,0x00]
; DIS: fmovem.l (%a3)+, %fpcr/%fpiar
fmovem.l (%a3)+, %fpcr/%fpiar

; ENC: fnop
; ENC-SAME: encoding: [0xf2,0x80,0x00,0x00]
; DIS: fnop
fnop

; ENC: fsave -(%sp)
; ENC-SAME: encoding: [0xf3,0x27]
; DIS: fsave -(%sp)
fsave -(%sp)

; ENC: frestore (%sp)+
; ENC-SAME: encoding: [0xf3,0x5f]
; DIS: frestore (%sp)+
frestore (%sp)+

; FCMP's register form uses a zero effective-address field.
; ENC: fcmp.x %fp0, %fp2
; ENC-SAME: encoding: [0xf2,0x00,0x01,0x38]
; DIS: fcmp.x %fp0, %fp2
fcmp.x %fp0, %fp2

; Motorola condition predicate 001110 is SNE.
; ENC: fsne %d1
; ENC-SAME: encoding: [0xf2,0x41,0x00,0x0e]
; DIS: fsne %d1
fsne %d1
