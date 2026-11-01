# RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

# NXP M68000 Family PRM 4-100: EOR takes Dn,EA, with a data-alterable
# destination. AND/OR use the corresponding Dn-to-EA opmode; all update CCR.
# CHECK: or.l %d0, (%a0)+
# CHECK-SAME: encoding: [0x81,0x98]
or.l %d0, (%a0)+
# CHECK: and.l %d0, (%a0)+
# CHECK-SAME: encoding: [0xc1,0x98]
and.l %d0, (%a0)+
# CHECK: eor.l %d0, (%a0)
# CHECK-SAME: encoding: [0xb1,0x90]
eor.l %d0, (%a0)

# CHECK: eor.l %d0, -(%a1)
# CHECK-SAME: encoding: [0xb1,0xa1]
eor.l %d0, -(%a1)
