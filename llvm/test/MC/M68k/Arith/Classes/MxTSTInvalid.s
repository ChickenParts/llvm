; RUN: not llvm-mc -triple=m68k -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

; TST is not immediate and byte-sized An direct is not a legal operand.
; ERR: error:
tst.b #1
; ERR: error:
tst.b %a0
