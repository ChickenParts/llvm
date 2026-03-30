# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat rom %t.o -o %t.rom
# RUN: od -A x -t x1 -N 4 %t.rom | FileCheck --check-prefix=SIG %s
# RUN: wc -c < %t.rom | FileCheck --check-prefix=SIZE %s

## BIOS option ROM signature: 55 AA followed by size in 512-byte blocks.
# SIG: 000000 55 aa 01

## ROM must be padded to 512-byte boundary.
# SIZE: 512

## Verify the checksum: all bytes in the ROM must sum to 0 (mod 256).
# RUN: od -A n -t u1 %t.rom | tr -s ' ' '\n' | awk '{s+=$1} END {print s%256}' \
# RUN:   | FileCheck --check-prefix=CKSUM %s
# CKSUM: 0

.section .text,"ax",@progbits
.globl _start
_start:
  lret
