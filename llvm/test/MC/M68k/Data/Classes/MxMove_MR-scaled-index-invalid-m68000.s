; RUN: not llvm-mc -triple=m68k -mcpu=M68000 %s 2>&1 | FileCheck %s

; Scale factors greater than one are available only with M68020 brief
; extensions.
; CHECK: error: scale other than 1 requires M68020
move.l %d0, (0,%a0,%d1.l*2)
