# RUN: llvm-mc -triple=m68k-linux -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations --hex-dump=.text %t | FileCheck %s
# Explicit long-suffix operands stay absolute.
# CHECK: 0x2 R_68K_32 .text 0x6
# CHECK: 0x00000000 4ef90000 00004e71
.text
jmp local.l
local.l:
nop
