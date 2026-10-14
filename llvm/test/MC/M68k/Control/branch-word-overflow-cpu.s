; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llvm-mc -triple=m68k -mcpu=M68010 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR

; An in-range 32-bit displacement does not turn a word-only CPU branch into
; a long branch. The resolved word fixup reports the overflow.
; ERR: error: PC-relative displacement out of range
bvs .Lfar
.space 32768
.Lfar:
