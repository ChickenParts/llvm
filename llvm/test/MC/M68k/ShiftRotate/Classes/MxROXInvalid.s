; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

; The encoded immediate shift count is 1..8; zero has no source meaning here.
; ERR: error:
; ERR: error:
; ERR: error:
roxr.b #0, %d0
roxl.l #9, %d0
roxr.b #-1, %d0
