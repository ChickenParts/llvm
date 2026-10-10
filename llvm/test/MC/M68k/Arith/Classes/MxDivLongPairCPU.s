; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s

; Both long-result forms require M68020 or later.
; CHECK: error: instruction requires a CPU feature not currently enabled
divsl.l %d3, %d0:%d1
divs.l %d3, %d0:%d1
