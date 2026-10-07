; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o - | llvm-objdump -d --mcpu=M68040 - | FileCheck %s --check-prefix=DIS

.text

; GNU m68k binutils 2.45 reference encodings for the ROM forms.
; ENC: bfins %d0, (%a0){%d1:%d2}
; ENC-SAME: encoding: [0xef,0xd0,0x08,0x62]
bfins %d0, (%a0){%d1:%d2}

; ENC: bfextu (%a0){%d0:%d1}, %d0
; ENC-SAME: encoding: [0xe9,0xd0,0x08,0x21]
bfextu (%a0){%d0:%d1}, %d0

; Exercise high register fields in the source, address, offset and width slots.
; ENC: bfins %d7, (%sp){%d6:%d5}
; ENC-SAME: encoding: [0xef,0xd7,0x79,0xa5]
bfins %d7, (%a7){%d6:%d5}
; ENC: bfextu (%sp){%d7:%d6}, %d7
; ENC-SAME: encoding: [0xe9,0xd7,0x79,0xe6]
bfextu (%a7){%d7:%d6}, %d7

; Keep the general memory operand parser path available around this extension.
; ENC: move.l (%a0), %d0
; ENC-SAME: encoding: [0x20,0x10]
move.l (%a0), %d0
; ENC: move.l (%a0)+, %d0
; ENC-SAME: encoding: [0x20,0x18]
move.l (%a0)+, %d0
; ENC: move.l -(%a0), %d0
; ENC-SAME: encoding: [0x20,0x20]
move.l -(%a0), %d0

; DIS: bfins %d0, (%a0){%d1:%d2}
; DIS: bfextu (%a0){%d0:%d1}, %d0
; DIS: bfins %d7, (%sp){%d6:%d5}
; DIS: bfextu (%sp){%d7:%d6}, %d7
; DIS: move.l (%a0), %d0
; DIS: move.l (%a0)+, %d0
; DIS: move.l -(%a0), %d0
