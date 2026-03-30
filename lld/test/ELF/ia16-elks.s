# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat elks %t.o -o %t.elks
# RUN: od -A x -t x1 -N 32 %t.elks | FileCheck --check-prefix=HDR %s
# RUN: od -A x -t x1 %t.elks | FileCheck --check-prefix=CODE %s

## ELKS a.out header (32 bytes, little-endian):
##   type    = 0x00000301  (bytes: 01 03 00 00)
##   hlen    = 32 (0x20)
##   reserved= 0
##   version = 1  (bytes: 01 00)
##   tseg    = text size
##   dseg    = data size
##   bseg    = bss size
##   entry   = 0 (entry at start of text)

# HDR: 000000 01 03 00 00 20 00 01 00

## Verify the code appears after the 32-byte header.
## _start is: movw $0x4c00, %ax = b8 00 4c; int $0x21 = cd 21
# CODE: 000020 b8 00 4c cd 21

.section .text,"ax",@progbits
.globl _start
_start:
  movw $0x4c00, %ax
  int $0x21

.section .data,"aw",@progbits
  .byte 0x42

.section .bss,"aw",@nobits
  .space 16
