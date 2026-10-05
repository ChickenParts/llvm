# RUN: llvm-mc -triple=m68k-apple-macho -mcpu=M68040 -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d %t.o | FileCheck %s

# The M68040 subtype enables the 32-bit branch encoding. llvm-objdump should
# use the Mach-O CPU subtype when no --mcpu option is supplied.

# CHECK-LABEL: 00000000 <_start>:
# CHECK-NEXT: 0: 60 ff ff ff ff f2     bra $fffffff2
# CHECK-NEXT: 6: 4e 71                 nop

.text
.globl _start
_start:
  .byte 0x60, 0xff, 0xff, 0xff, 0xff, 0xf2
  nop
