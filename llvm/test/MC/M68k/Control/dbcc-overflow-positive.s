; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s

dbra %d0, .Lfar
.org 32770
.Lfar:

; CHECK: error:
; CHECK-SAME: out of range
