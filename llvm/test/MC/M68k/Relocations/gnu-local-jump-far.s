# RUN: llvm-mc -triple=m68k-linux -mcpu=M68020 -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations --hex-dump=.text %t | FileCheck %s
# RUN: llvm-mc -triple=m68k-linux -mcpu=M68000 -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations --hex-dump=.text %t | FileCheck %s
# Forward local targets outside the signed word range grow to absolute.
# CHECK: 0x2 R_68K_32 .text 0x9C4C
# CHECK: 0x8 R_68K_32 .text 0x9C4C
# CHECK: 0x00000000 4ef90000 00004eb9 00000000
.text
jmp far
jsr far
.space 40000
far:
rts
