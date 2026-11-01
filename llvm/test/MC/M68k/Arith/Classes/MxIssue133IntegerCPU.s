# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s

# Long MULS and address-register-direct TST are unavailable on M68000.
# CHECK-COUNT-2: error: instruction requires a CPU feature not currently enabled
muls.l %d1, %d0
tst.w %a0
