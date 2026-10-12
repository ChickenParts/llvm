; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 -filetype=obj %s -o %t
; RUN: llvm-readobj --relocations --sections --section-data %t | FileCheck %s --check-prefix=OBJ

start:
; Explicit .s and .b suffixes both select the short conditional-branch form.
; ENC: beq.s forward
; ENC-SAME: encoding: [0x67,0x02]
beq.s forward
nop
forward:
nop
; ENC: bne.b start
; ENC-SAME: encoding: [0x66,0xf8]
bne.b start
nop
; An unresolved target keeps an 8-bit PC-relative relocation and a 2-byte
; instruction; it must not silently select the relaxable unsuffixed form.
; ENC: beq.s external_short
; ENC-SAME: encoding: [0x67,A]
beq.s external_short
rts

; OBJ: R_68K_PC8 external_short
; OBJ: 0000: 67024E71 4E7166F8 4E716700 4E75
