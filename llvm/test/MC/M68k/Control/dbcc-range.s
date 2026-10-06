; RUN: llvm-mc -triple=m68k -mcpu=M68000 -motorola-integers -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -motorola-integers -filetype=obj %s -o %t
; RUN: llvm-objdump -d --start-address=0x7ffe %t | FileCheck %s --check-prefix=MIN

; The positive signed-16 maximum is a legal field value.
; ENC: dbf %d0, $7fff
; ENC-SAME: encoding: [0x51,0xc8,0x7f,0xff]
dbra %d0, $7fff

; The negative signed-16 minimum is reached from address 0x7ffe, with the PC
; base at 0x8000 (the displacement extension word).
.section .text.minimum,"ax",@progbits
.Lzero:
.org 32766
dbra %d1, .Lzero

; MIN: 7ffe: 51 c9 80 00 dbf %d1, $8000
