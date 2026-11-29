# RUN: llvm-mc -triple=m68k-linux -mcpu=M68020 -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations --hex-dump=.text %t | FileCheck %s
# A binding declared after the reference must still prevent local relaxation.
# CHECK: 0x2 R_68K_32 late_global 0x0
# CHECK: 0x8 R_68K_32 late_weak 0x0
# CHECK: 0xE R_68K_32 hidden_global 0x0
# CHECK: 0x00000000 4ef90000 00004eb9 00000000 4ef90000
.text
jmp late_global
jsr late_weak
jmp hidden_global
.globl late_global
.hidden hidden_global
.globl hidden_global
.weak late_weak
late_global:
nop
late_weak:
nop
hidden_global:
nop
