; RUN: llvm-mc -triple=m68k -mcpu=M68010 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68010 -filetype=obj %s -o %t
; RUN: llvm-objdump --mcpu=M68010 -d %t | FileCheck %s --check-prefix=DIS

; MOVEC's extension register field is D/A followed by the register number,
; while VBR is control register 0x801.
; ENC: movec %vbr, %d0
; ENC-SAME: encoding: [0x4e,0x7a,0x08,0x01]
movec %vbr, %d0
; ENC: movec %vbr, %a0
; ENC-SAME: encoding: [0x4e,0x7a,0x88,0x01]
movec %vbr, %a0
; ENC: movec %d0, %vbr
; ENC-SAME: encoding: [0x4e,0x7b,0x08,0x01]
movec %d0, %vbr
; ENC: movec %a0, %vbr
; ENC-SAME: encoding: [0x4e,0x7b,0x88,0x01]
movec %a0, %vbr

; USP is a separate privileged register, not address register A7.
; ENC: move.l %usp, %a0
; ENC-SAME: encoding: [0x4e,0x68]
move.l %usp, %a0
; ENC: move.l %a0, %usp
; ENC-SAME: encoding: [0x4e,0x60]
move.l %a0, %usp

; PEA accepts control effective addresses, including register-indirect,
; displacement, absolute long, and PC-relative forms.
; ENC: pea (%a0)
; ENC-SAME: encoding: [0x48,0x50]
pea (%a0)
; ENC: pea (8,%a1)
; ENC-SAME: encoding: [0x48,0x69,0x00,0x08]
pea (8,%a1)
; ENC: pea $1234
; ENC-SAME: encoding: [0x48,0x79,0x00,0x00,0x12,0x34]
pea 0x1234
; ENC: pea $12345678
; ENC-SAME: encoding: [0x48,0x79,0x12,0x34,0x56,0x78]
pea 0x12345678
; ENC: pea target
; ENC-SAME: encoding: [0x48,0x79,A,A,A,A]
pea target
; ENC: pea (0,%pc)
; ENC-SAME: encoding: [0x48,0x7a,0x00,0x00]
pea (0,%pc)

target:
  rts

; DIS: movec %vbr, %d0
; DIS: movec %vbr, %a0
; DIS: movec %d0, %vbr
; DIS: movec %a0, %vbr
; DIS: move.l %usp, %a0
; DIS: move.l %a0, %usp
; DIS: pea (%a0)
; DIS: pea (8,%a1)
; DIS: pea $1234
; DIS: pea $12345678
; DIS: pea
; DIS: pea (0,%pc)
