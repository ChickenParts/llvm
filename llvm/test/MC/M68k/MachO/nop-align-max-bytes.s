; RUN: llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t
; RUN: llvm-readobj --sections --section-data %t | FileCheck %s

; The maximum-byte limit suppresses padding even when the requested alignment
; cannot be formed from whole NOP instructions.
.section __TEXT,__text,regular,pure_instructions
.byte 0
.p2align 2,,2
.byte 0

; CHECK: SectionData (
; CHECK-NEXT: 0000: 0000
