# RUN: not llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s 2>&1 | FileCheck %s

# Keep the width, register-class, and EOR direction restrictions explicit.
# CHECK-COUNT-7: error:
muls.l %a0, %d0
tst.b %a0
adda.b %d0, %a0
eor.l (%a0), %d0
eori.w #16, %ccr
eori.b #16, %sr
eori.b #16, %a0
