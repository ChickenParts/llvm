# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: echo 'SECTIONS { .text : { *(.text) } .far : { *(.far) } }' > %t.ld
# RUN: not ld.lld -m elf_ia16 --oformat=ne -T %t.ld %t.o -o /dev/null 2>&1 | FileCheck %s
# CHECK: NE PC-relative relocation crosses code segments
.section .text,"ax",@progbits
.globl _start
_start:
.word 0
.reloc _start, R_386_PC16, target
.section .far,"ax",@progbits
target: ret
