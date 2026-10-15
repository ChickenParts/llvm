; RUN: llvm-mc -triple=m68k -mcpu=M68040 \
; RUN:   -m68k-register-prefix-optional -show-encoding %s \
; RUN:   | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 \
; RUN:   -m68k-register-prefix-optional -filetype=obj %s -o - \
; RUN:   | llvm-objdump -d --mcpu=M68040 - | FileCheck %s --check-prefix=DIS

.text

; GNU m68k binutils 2.45 canonical encodings; the Sun spellings below must
; select these same existing bit-field instructions.
; ENC: bfins %d0, (%a0){%d1:%d2}
; ENC-SAME: encoding: [0xef,0xd0,0x08,0x62]
bfins %d0, (%a0){%d1:%d2}

; ENC: bfins %d0, (%a0){%d1:%d2}
; ENC-SAME: encoding: [0xef,0xd0,0x08,0x62]
bfins d0,a0@{d1:d2}

; ENC: bfextu (%a0){%d0:%d1}, %d0
; ENC-SAME: encoding: [0xe9,0xd0,0x08,0x21]
bfextu (%a0){%d0:%d1}, %d0

; ENC: bfextu (%a0){%d0:%d1}, %d0
; ENC-SAME: encoding: [0xe9,0xd0,0x08,0x21]
bfextu a0@{d0:d1},d0

; DIS: bfins %d0, (%a0){%d1:%d2}
; DIS: bfins %d0, (%a0){%d1:%d2}
; DIS: bfextu (%a0){%d0:%d1}, %d0
; DIS: bfextu (%a0){%d0:%d1}, %d0
