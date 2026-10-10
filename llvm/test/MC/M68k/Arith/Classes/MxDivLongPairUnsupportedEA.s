; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s

; Address-register direct is not a legal DIVS long source EA.
divsl.l %a0, %d0:%d1
; Absolute-long syntax is legal in the ISA, but this parser currently shares
; its class with absolute short and cannot select the correct extension.
divsl.l 0x12345678, %d0:%d1
; PC-relative is legal in the ISA table but is not modeled by these pair MC
; records yet.
divsl.l 8(%pc), %d0:%d1

; CHECK-COUNT-3: error:
