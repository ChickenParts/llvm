; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s

.byte 0
.Ltarget:
.org 32768
dbra %d1, .Ltarget

; CHECK: error:
; CHECK-SAME: out of range
