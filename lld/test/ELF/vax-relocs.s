# REQUIRES: vax
# RUN: split-file %s %t
# RUN: llvm-mc -filetype=obj -triple=vax-unknown-elf %t/main.s -o %t/main.o
# RUN: llvm-mc -filetype=obj -triple=vax-unknown-elf %t/defs.s -o %t/defs.o
# RUN: ld.lld --image-base=0x1000 -e _start -Ttext=0x1000 %t/main.o %t/defs.o -o %t/a.out
# RUN: llvm-readobj -r %t/a.out | FileCheck %s --check-prefix=LINKED
# RUN: llvm-objdump -d %t/a.out | FileCheck %s --check-prefix=DISASM
# RUN: llvm-mc -filetype=obj -triple=vax-unknown-elf %t/overflow.s -o %t/overflow.o
# RUN: not ld.lld --image-base=0x1000 -Ttext=0x1000 %t/overflow.o %t/defs.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=OVERFLOW

# LINKED-NOT: R_VAX
# DISASM: movl
# DISASM: calls
# OVERFLOW: out of range

#--- main.s
  .text
  .globl _start
_start:
  movl glob, %r0
  calls $0, callee

#--- defs.s
  .text
  .globl callee
callee:
  ret
  .data
  .globl glob
glob:
  .long 0

#--- overflow.s
  .text
  .globl _start
_start:
  brb glob
