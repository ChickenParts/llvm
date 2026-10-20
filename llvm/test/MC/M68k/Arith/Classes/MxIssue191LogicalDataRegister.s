# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -show-encoding %s | FileCheck %s

# Data-register direct sources remain valid in each logical size.
# CHECK: and.b %d0, %d1
# CHECK-SAME: encoding: [0xc2,0x00]
and.b %d0, %d1
# CHECK: and.w %d0, %d1
# CHECK-SAME: encoding: [0xc2,0x40]
and.w %d0, %d1
# CHECK: and.l %d0, %d1
# CHECK-SAME: encoding: [0xc2,0x80]
and.l %d0, %d1
# CHECK: or.b %d0, %d1
# CHECK-SAME: encoding: [0x82,0x00]
or.b %d0, %d1
# CHECK: or.w %d0, %d1
# CHECK-SAME: encoding: [0x82,0x40]
or.w %d0, %d1
# CHECK: or.l %d0, %d1
# CHECK-SAME: encoding: [0x82,0x80]
or.l %d0, %d1
