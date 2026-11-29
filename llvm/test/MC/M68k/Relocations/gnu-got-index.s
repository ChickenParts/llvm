# RUN: llvm-mc -triple=m68k-linux -mcpu=M68020 -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations --hex-dump=.text %t | FileCheck %s
# CHECK: 0x4 R_68K_GOTOFF32 main 0x0
# CHECK: 0xC R_68K_GOTOFF16 main 0x0
# CHECK: 0x00000000 20350930 00000000 20350920 0000
move.l main@GOT(%a5,%d0.l), %d0
move.l main@GOT.w(%a5,%d0.l), %d0
