; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding < %s 2>&1 | FileCheck %s --check-prefix=ERR

; The PRM permits Dn direct only for byte, word, long, and single formats;
; extended/double-register transfers, An direct, and immediate destinations
; are not valid FMOVE effective addresses.
; ERR-COUNT-5: error:
fmove.d %d0, %fp0
fmove.x %d0, %fp0
fmove.x #1, %fp0
fmove.d %fp0, %a0
fmove.l %fp0, #1
