; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t
; RUN: llvm-readobj --sections --section-data %t | FileCheck %s

; The byte displacement limits remain available to explicit short branches.
beq.b 127
bne.s -128
rts

; CHECK: 0000: 677F 6680 4E75
