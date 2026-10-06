; RUN: not llvm-mc -triple=m68k -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

; CMPM's EA fields are fixed to postincrement address registers.
; ERR: error:
cmpm.b (%a0), (%a1)+
; ERR: error:
cmpm.l %d0, %d1
