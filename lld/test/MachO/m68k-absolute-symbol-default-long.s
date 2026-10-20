# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %s -o %t.o
# RUN: ld64.lld -arch m68k -static -preload -e _start \
# RUN:   -segalign 4 -segaddr __TEXT 0x04000000 %t.o -o %t
# RUN: llvm-objdump --macho --no-print-imm-hex -d %t | FileCheck %s

# The destination is in a separate data section. Its unqualified reference
# must use a full address so this high-base static image can link.
# CHECK: eor.l %d0, $[[#%x, TARGET:]]:l
# CHECK: or.l %d1, $[[#%x, TARGET]]:l

.section __TEXT,__text
.globl _start
_start:
  eor.l %d0, _target
  or.l %d1, _target
  rts

.section __DATA,__data
_target:
  .long 0
