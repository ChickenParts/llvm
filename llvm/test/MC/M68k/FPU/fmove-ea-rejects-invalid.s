; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding < %s 2>&1 | FileCheck %s --check-prefix=ERR

; The PRM permits Dn direct only for byte, word, long, and single formats.
; Dn direct with D/X, An direct, and immediate destinations are invalid.
; Immediate sources are tested separately because D/X are valid formats.
; ERR-COUNT-4: error:
fmove.d %d0, %fp0
fmove.x %d0, %fp0
fmove.d %fp0, %a0
fmove.l %fp0, #1
