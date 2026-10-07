; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=INVALID

; INVALID-COUNT-5: error:
asl.l #0, %d0
asl.l #9, %d0
mulu.w #5, %a0
mulu.l #1, %d0:%a0
or.l #1, %sr
