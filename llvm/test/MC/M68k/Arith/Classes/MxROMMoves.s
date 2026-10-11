; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o - | llvm-objdump -d --mcpu=M68040 - | FileCheck %s --check-prefix=DIS

.text

; GNU m68k binutils 2.45 reference encodings for the ROM forms.
; ENC: or.w #9984, -(%sp)
; ENC-SAME: encoding: [0x00,0x67,0x27,0x00]
or.w #9984, -(%sp)

; MOVES is privileged and available from M68010. Its alternate-space function
; code is implicit: SFC for memory reads and DFC for memory writes.
; ENC: moves.l (%a0), %d0
; ENC-SAME: encoding: [0x0e,0x90,0x00,0x00]
moves.l (%a0), %d0
; ENC: moves.b (%a0), %d0
; ENC-SAME: encoding: [0x0e,0x10,0x00,0x00]
moves.b (%a0), %d0
; ENC: moves.l %d0, (%a0)
; ENC-SAME: encoding: [0x0e,0x90,0x08,0x00]
moves.l %d0, (%a0)
; ENC: moves.w %d0, (%a0)
; ENC-SAME: encoding: [0x0e,0x50,0x08,0x00]
moves.w %d0, (%a0)
; ENC: moves.b %d0, (%a0)
; ENC-SAME: encoding: [0x0e,0x10,0x08,0x00]
moves.b %d0, (%a0)

; DIS: or.w #9984, -(%sp)
; DIS: moves.l (%a0), %d0
; DIS: moves.b (%a0), %d0
; DIS: moves.l %d0, (%a0)
; DIS: moves.w %d0, (%a0)
; DIS: moves.b %d0, (%a0)
