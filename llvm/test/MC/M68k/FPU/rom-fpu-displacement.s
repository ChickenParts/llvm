; RUN: llvm-mc -triple=m68k -mcpu=M68020 -mattr=+isa-68881 -show-encoding < %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -mattr=+isa-68881 -filetype=obj %s -o %t
; RUN: llvm-objdump -d --mcpu=M68020 --mattr=+isa-68881 %t | \
; RUN:   FileCheck %s --check-prefix=DIS

; FPU displacement forms from the MC68881/MC68882 User's Manual.
; FMOVEM's static mask for a control EA uses the FP0..FP7 bit order.
; The extension word precedes the effective-address displacement.

; ENC: fmovem.x %fp2-%fp7, (68,%a0)
; ENC-SAME: encoding: [0xf2,0x28,0xf0,0x3f,0x00,0x44]
; DIS: fmovem.x %fp2-%fp7, (68,%a0)
fmovem.x %fp2-%fp7, 68(%a0)

; ENC: fmovem.x (68,%a0), %fp2-%fp7
; ENC-SAME: encoding: [0xf2,0x28,0xd0,0x3f,0x00,0x44]
; DIS: fmovem.x (68,%a0), %fp2-%fp7
fmovem.x 68(%a0), %fp2-%fp7

; Control masks encode FPCR/FPSR/FPIAR in bits 12/11/10.
; ENC: fmovem.l %fpcr/%fpsr/%fpiar, (140,%a0)
; ENC-SAME: encoding: [0xf2,0x28,0xbc,0x00,0x00,0x8c]
; DIS: fmovem.l %fpcr/%fpsr/%fpiar, (140,%a0)
fmovem.l %fpcr/%fpsr/%fpiar, 140(%a0)

; ENC: fmovem.l (140,%a0), %fpcr/%fpsr/%fpiar
; ENC-SAME: encoding: [0xf2,0x28,0x9c,0x00,0x00,0x8c]
; DIS: fmovem.l (140,%a0), %fpcr/%fpsr/%fpiar
fmovem.l 140(%a0), %fpcr/%fpsr/%fpiar

; FINT's D format selects a double-precision memory source.
; ENC: fint.d (4,%sp), %fp0
; ENC-SAME: encoding: [0xf2,0x2f,0x54,0x01,0x00,0x04]
; DIS: fint.d (4,%sp), %fp0
fint.d 4(%sp), %fp0

; Scalar FMOVE uses the same selector values as singleton FMOVEM control
; masks, so the ordinary decoder must retain priority for FPCR and FPSR.
; ENC: fmove.l %fpcr, (8,%a0)
; ENC-SAME: encoding: [0xf2,0x28,0xb0,0x00,0x00,0x08]
; DIS: fmove.l %fpcr, (8,%a0)
fmove.l %fpcr, 8(%a0)

; ENC: fmove.l (8,%a0), %fpcr
; ENC-SAME: encoding: [0xf2,0x28,0x90,0x00,0x00,0x08]
; DIS: fmove.l (8,%a0), %fpcr
fmove.l 8(%a0), %fpcr

; ENC: fmove.l %fpsr, (8,%a0)
; ENC-SAME: encoding: [0xf2,0x28,0xa8,0x00,0x00,0x08]
; DIS: fmove.l %fpsr, (8,%a0)
fmove.l %fpsr, 8(%a0)

; ENC: fmove.l (8,%a0), %fpsr
; ENC-SAME: encoding: [0xf2,0x28,0x88,0x00,0x00,0x08]
; DIS: fmove.l (8,%a0), %fpsr
fmove.l 8(%a0), %fpsr

; A singleton control mask uses the same opcode as scalar FMOVE, so the
; disassembler canonicalizes it to FMOVE. Multi-register masks use FMOVEM.
; ENC: fmovem.l %fpiar, (140,%a0)
; ENC-SAME: encoding: [0xf2,0x28,0xa4,0x00,0x00,0x8c]
; DIS: fmove.l %fpiar, (140,%a0)
fmovem.l %fpiar, 140(%a0)

; ENC: fmovem.l (140,%a0), %fpiar
; ENC-SAME: encoding: [0xf2,0x28,0x84,0x00,0x00,0x8c]
; DIS: fmove.l (140,%a0), %fpiar
fmovem.l 140(%a0), %fpiar

; ENC: fmovem.l %fpcr/%fpiar, (140,%a0)
; ENC-SAME: encoding: [0xf2,0x28,0xb4,0x00,0x00,0x8c]
; DIS: fmovem.l %fpcr/%fpiar, (140,%a0)
fmovem.l %fpcr/%fpiar, 140(%a0)

; ENC: fmovem.l (140,%a0), %fpcr/%fpiar
; ENC-SAME: encoding: [0xf2,0x28,0x94,0x00,0x00,0x8c]
; DIS: fmovem.l (140,%a0), %fpcr/%fpiar
fmovem.l 140(%a0), %fpcr/%fpiar
