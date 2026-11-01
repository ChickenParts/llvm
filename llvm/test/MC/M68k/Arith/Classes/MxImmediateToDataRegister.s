# RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

# Dedicated long immediate instructions use their architectural encodings.
# CHECK: andi.l #3, %d1{{.*}}encoding: [0x02,0x81,0x00,0x00,0x00,0x03]
andi.l #3, %d1
# CHECK: addi.l #18, %d1{{.*}}encoding: [0x06,0x81,0x00,0x00,0x00,0x12]
addi.l #18, %d1
# CHECK: subi.l #32, %d0{{.*}}encoding: [0x04,0x80,0x00,0x00,0x00,0x20]
subi.l #32, %d0

# Generic arithmetic-immediate syntax retains the existing effective-address
# encodings rather than selecting the dedicated instructions.
# CHECK: and.l #3, %d1{{.*}}encoding: [0xc2,0xbc,0x00,0x00,0x00,0x03]
and.l #3, %d1
# CHECK: add.l #18, %d1{{.*}}encoding: [0xd2,0xbc,0x00,0x00,0x00,0x12]
add.l #18, %d1
# CHECK: sub.l #32, %d0{{.*}}encoding: [0x90,0xbc,0x00,0x00,0x00,0x20]
sub.l #32, %d0
