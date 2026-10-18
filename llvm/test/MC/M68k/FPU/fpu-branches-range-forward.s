; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.o 2>&1 \
; RUN:   | FileCheck %s

; A forward displacement above the signed word limit is diagnosed instead
; of truncated.
fbge.w .Lfar_forward
.space 32766
.Lfar_forward:

; CHECK: error: PC-relative displacement out of range
