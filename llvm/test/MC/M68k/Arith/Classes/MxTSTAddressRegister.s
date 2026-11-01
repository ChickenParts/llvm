# RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s

# NXP M68000 Family PRM 4-193: An direct is available on 68020+ for word
# and long TST, but not for byte TST.
# CHECK: tst.w %a0
# CHECK-SAME: encoding: [0x4a,0x48]
tst.w %a0
# CHECK: tst.l %a0
# CHECK-SAME: encoding: [0x4a,0x88]
tst.l %a0
