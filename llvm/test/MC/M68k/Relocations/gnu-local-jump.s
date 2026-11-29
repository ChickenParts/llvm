# RUN: llvm-mc -triple=m68k-linux -mcpu=M68020 -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations --hex-dump=.text %t | FileCheck %s
# RUN: llvm-mc -triple=m68k-linux -mcpu=M68000 -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations --hex-dump=.text %t | FileCheck %s
# GNU as chooses word PC-relative JMP/JSR for local same-section targets.
# CHECK: 0x16 R_68K_32 global_target 0x0
# CHECK: 0x1C R_68K_32 external 0x0
# CHECK: 0x22 R_68K_32 external 0x0
# CHECK: 0x2E R_68K_32 .other 0x0
# CHECK: 0x00000000 4efa0008 4eba0004 4e714efa fffe4eba
# CHECK: 0x00000010 fffa4e71 4ef90000 00004eb9 00000000
# CHECK: 0x00000020 4ef90000 00004ef9 12345678 4ef90000
# CHECK: 0x00000030 0000
.text
jmp target
jsr target
nop
target:
jmp target
jsr target
.globl global_target
global_target:
nop
jmp global_target
jsr external
jmp external
jmp 0x12345678
.section .other,"ax"
other_target:
nop
.text
jmp other_target
