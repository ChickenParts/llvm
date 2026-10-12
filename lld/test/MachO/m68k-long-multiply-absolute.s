# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68020 -filetype=obj %t/long.s -o %t/long.o
# RUN: ld64.lld -arch m68k -static -preload -e _start -segalign 0x1000 -segaddr __TEXT 0x15f000 -segaddr __DATA 0x160000 %t/long.o -o %t/long
# RUN: llvm-nm -n %t/long | FileCheck %s --check-prefix=ADDR
# RUN: llvm-objdump --macho --no-print-imm-hex -d %t/long | FileCheck %s --check-prefix=CODE
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68020 -filetype=obj %t/short.s -o %t/short.o
# RUN: not ld64.lld -arch m68k -static -preload -e _start -segalign 0x1000 -segaddr __TEXT 0x15f000 -segaddr __DATA 0x160000 %t/short.o -o %t/short 2>&1 | FileCheck %s --check-prefix=SHORT

# Pin the data symbol past the 16-bit absolute address range. A default long
# multiply must link with a 32-bit address field that resolves to this symbol.
# ADDR: 00160000 D _framebytewidth
# CODE: 15f000: 4c 39 78 00 00 16 00 00 muls.l $160000:l, %d7
# SHORT: error: {{.*}} relocation VANILLA is out of range: 1441792 is not in [0, 65535]

#--- long.s
.section __TEXT,__text
.globl _start
_start:
  muls.l _framebytewidth, %d7
  rts
.section __DATA,__data
.globl _framebytewidth
_framebytewidth:
  .long 4

#--- short.s
.section __TEXT,__text
.globl _start
_start:
  muls.l _framebytewidth:w, %d7
  rts
.section __DATA,__data
.globl _framebytewidth
_framebytewidth:
  .long 4
