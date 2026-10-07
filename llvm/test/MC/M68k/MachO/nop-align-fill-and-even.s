; RUN: llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t
; RUN: llvm-readobj --sections --section-data %t | FileCheck %s

; An explicit fill byte is data, not an instruction NOP. Normal even-offset
; code alignment continues to use the 16-bit NOP encoding.
.section __TEXT,__text,regular,pure_instructions
.byte 0
.p2align 1, 0xaa
.byte 0, 0
nop
.p2align 2
nop

; CHECK: SectionData (
; CHECK-NEXT: 0000: 00AA0000 4E714E71 4E71
