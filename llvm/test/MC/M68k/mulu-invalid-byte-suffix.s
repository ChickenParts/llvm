; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

; MULU has word and 68020 long forms, never a byte form.
; ERR: error:
mulu.b #5,%d1
