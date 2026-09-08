# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat omf %t.o -o %t.obj
# RUN: od -A x -t x1 -N 1 %t.obj | FileCheck --check-prefix=THEADR %s
# RUN: llvm-objdump --private-headers %t.obj | FileCheck --check-prefix=HDR %s

## OMF file must start with THEADR record type (0x80).
# THEADR: 000000 80

## Verify the file contains the public symbol name "_start".
# RUN: llvm-objdump --private-headers %t.obj | FileCheck --check-prefix=SYM %s
# SYM: _start

## Verify MODEND record (0x8a) is present somewhere in the file.
# RUN: od -A x -t x1 %t.obj | FileCheck --check-prefix=MODEND %s
# MODEND: 8a

## NOBITS must be represented by SEGDEF length without LEDATA zero fill.
# HDR: .bss class=BSS length=0x20

.section .text,"ax",@progbits
.globl _start
_start:
  ret

.section .bss,"aw",@nobits
.space 32
