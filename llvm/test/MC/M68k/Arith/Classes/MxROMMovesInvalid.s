; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=INVALID

; MOVES only accepts memory-alterable effective addresses.
; INVALID-COUNT-4: error:
moves.l #1, %d0
moves.l %d0, %d1
moves.l %d0, 4(%pc)
moves.q %d0, (%a0)
