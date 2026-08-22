# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -filetype=obj -triple=m68k %t/main.s -o %t/main.o
# RUN: llvm-mc -filetype=obj -triple=m68k %t/defs.s -o %t/defs.o
# RUN: ld.lld --emit-relocs -e _start -Ttext=0x1000 -Tdata=0x2000 \
# RUN:   %t/main.o %t/defs.o -o %t/a.out
# RUN: llvm-readobj --file-headers --relocations %t/a.out | FileCheck %s
# RUN: llvm-objdump -s --section=.text %t/a.out | FileCheck --check-prefix=CONTENTS %s
# RUN: llvm-mc -filetype=obj -triple=m68k %t/overflow.s -o %t/overflow.o
# RUN: not ld.lld -Ttext=0x1000 -Tdata=0x2000 %t/overflow.o %t/defs.o \
# RUN:   -o /dev/null 2>&1 | FileCheck --check-prefix=OVERFLOW %s

# CHECK: Machine: EM_68K (0x4)
# CHECK: R_68K_32 global
# CHECK: R_68K_PC16 callee

# CONTENTS: Contents of section .text:
# CONTENTS-NEXT: 1000 00002000 00024e71

# OVERFLOW: relocation R_68K_8 out of range

#--- main.s
.text
.globl _start
_start:
  .long global
  .short callee - .

#--- defs.s
.text
.globl callee
callee:
  nop

.data
.globl global
global:
  .long 0

#--- overflow.s
.text
.globl _start
_start:
  .byte global
