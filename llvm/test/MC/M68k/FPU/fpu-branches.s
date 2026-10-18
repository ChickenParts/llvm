; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s \
; RUN:   | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.o
; RUN: llvm-objdump -d --mcpu=M68040 %t.o \
; RUN:   | FileCheck %s --check-prefix=DIS

; The FPSP short names select the native FPU's non-ordered-aware predicates.
; FBGE is UGE (FPCC 0x13); FBOGE is the distinct ordered OGE (FPCC 0x03).
; The unsuffixed legacy form selects a word displacement.
; ENC: fbge.w $4
; ENC-SAME: encoding: [0xf2,0x93,0x00,0x04]
fbge 4

; Keep the six branch conditions used by the original FPSP on their proper
; FPCC predicates.
; ENC: fbeq.w $4
; ENC-SAME: encoding: [0xf2,0x81,0x00,0x04]
fbeq.w 4
; ENC: fble.w $4
; ENC-SAME: encoding: [0xf2,0x95,0x00,0x04]
fble.w 4
; ENC: fblt.w $4
; ENC-SAME: encoding: [0xf2,0x94,0x00,0x04]
fblt.w 4
; ENC: fbne.w $4
; ENC-SAME: encoding: [0xf2,0x8e,0x00,0x04]
fbne.w 4
; ENC: fbgt.w $4
; ENC-SAME: encoding: [0xf2,0x92,0x00,0x04]
fbgt.w 4

; The ordered aliases stay distinct from the FPSP short names.
; ENC: fboge.w $4
; ENC-SAME: encoding: [0xf2,0x83,0x00,0x04]
fboge.w 4
; ENC: fbole.w $4
; ENC-SAME: encoding: [0xf2,0x85,0x00,0x04]
fbole.w 4
; ENC: fbolt.w $4
; ENC-SAME: encoding: [0xf2,0x84,0x00,0x04]
fbolt.w 4
; ENC: fbogt.w $4
; ENC-SAME: encoding: [0xf2,0x82,0x00,0x04]
fbogt.w 4

; FBcc.L is an FPU encoding independent of generic Bcc.L support, and the
; legacy concatenated L suffix is accepted.
; ENC: fbge.l $4
; ENC-SAME: encoding: [0xf2,0xd3,0x00,0x00,0x00,0x04]
fbgel 4
; ENC: fbeq.l $4
; ENC-SAME: encoding: [0xf2,0xc1,0x00,0x00,0x00,0x04]
fbeq.l 4
; ENC: fboge.l $4
; ENC-SAME: encoding: [0xf2,0xc3,0x00,0x00,0x00,0x04]
fboge.l 4

; GNU's alternate not-equal spelling names the same condition.
; ENC: fbne.w $4
; ENC-SAME: encoding: [0xf2,0x8e,0x00,0x04]
fbneq 4

; DIS: fbge.w
; DIS: fbeq.w
; DIS: fboge.w
; DIS: fbge.l
; DIS: fbeq.l
; DIS: fboge.l
