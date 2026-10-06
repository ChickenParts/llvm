; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

; EXTB.L requires M68020 or later.
; ERR: error:
extb.l %d0
