; RUN: not llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s

; Zero in an 8-bit branch field selects an extension word on every M68k CPU.
beq.s .Lnext
.Lnext:
rts

; CHECK: error:
; CHECK-SAME: short branch displacement uses the zero extension sentinel
