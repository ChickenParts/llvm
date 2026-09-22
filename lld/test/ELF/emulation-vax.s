# REQUIRES: vax
# RUN: split-file %s %t
# RUN: llvm-mc -filetype=obj -triple=vax-unknown-elf %t/main.s -o %t/main.o
# RUN: ld.lld -m elf32vax -e _start %t/main.o -o %t/out
# RUN: llvm-readobj --file-headers %t/out | FileCheck %s --check-prefix=EMVAX

# EMVAX: Machine: EM_VAX

#--- main.s
  .text
  .globl _start
_start:
  ret
