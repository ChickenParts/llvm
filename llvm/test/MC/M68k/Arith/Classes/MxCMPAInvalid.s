; RUN: not llvm-mc -triple=m68k -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

; CMPA destinations are address registers and byte size is not defined.
; ERR: error:
cmpa.l %a0, %d1
; ERR: error:
cmpa.b %a0, %a1
; Privileged control registers are not generic effective-address registers.
; ERR: error:
cmpa.l %vbr, %a0
