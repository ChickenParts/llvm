; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s

; Address-register direct and PC-relative sources are not legal DIVS long EAs.
divsl.l %a0, %d0:%d1
; Absolute-long syntax currently shares a parser class with absolute short and
; cannot be emitted safely until the parser can select the correct extension.
divsl.l 0x12345678, %d0:%d1
; PC-relative sources are also not part of the data-alterable operand set.
divsl.l 8(%pc), %d0:%d1

; CHECK-COUNT-3: error:
