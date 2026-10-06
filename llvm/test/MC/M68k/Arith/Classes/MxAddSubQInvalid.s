; RUN: not llvm-mc -triple=m68k -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

; M68000 PRM 4-181 limits the quick immediate to 1..8. Byte is illegal for An.
; ERR: error:
subq.l #0, %d0
; ERR: error:
subq.l #9, %d0
; ERR: error:
subq.l #-1, %d0
; ERR: error:
subq.l #quick_count, %d0
; ERR: error:
subq.b #1, %a0
