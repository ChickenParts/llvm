; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding < %s 2>&1 | FileCheck %s --check-prefix=ERR

; Immediate sources are valid for these formats in the PRM, but their
; non-32-bit encodings are not implemented by this MC batch.
; ERR-COUNT-2: error:
fmove.d #1, %fp0
fmove.x #1, %fp0
