; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s

; Long immediate multiply is available from M68020.
; CHECK: error: instruction requires a CPU feature not currently enabled
mulu.l #1, %d1:%d0
