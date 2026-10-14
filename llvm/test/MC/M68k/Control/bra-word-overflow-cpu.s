; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llvm-mc -triple=m68k -mcpu=M68010 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR

; BRA follows the same word-width ceiling as conditional branches.
; ERR: error: PC-relative displacement out of range
bra .Lfar
.space 32768
.Lfar:
