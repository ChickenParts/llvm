# RUN: llvm-mc -triple=ia16-unknown-elf -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations %t | FileCheck %s
# CHECK: R_386_IA16_PCREL16_CHECKED helper

.code16
.section .text.call,"ax",@progbits
.globl entry
entry:
  .byte 0xe9
  .short -2
  .reloc entry+1, R_386_IA16_PCREL16_CHECKED, helper
.section .text.tail,"ax",@progbits
.globl helper
helper:
  retw
