# RUN: %clang -cc1as -triple m68k-linux-gnu -target-cpu M68040 -filetype asm -show-encoding -o - %s | FileCheck %s

# CHECK: {{^[[:space:]]*}}moveq #0, %d0
# CHECK-SAME: encoding: [0x70,0x00]
moveq.l #0, %d0
# CHECK: {{^[[:space:]]*}}moveq #-1, %d0
# CHECK-SAME: encoding: [0x70,0xff]
moveq.l #-1, %d0
# CHECK: {{^[[:space:]]*}}cmpa.l #-1, %a0
# CHECK-SAME: encoding: [0xb1,0xfc,0xff,0xff,0xff,0xff]
cmp.l #-1, %a0
# CHECK: {{^[[:space:]]*}}cmpi.l #17, %d1
# CHECK-SAME: encoding: [0x0c,0x81,0x00,0x00,0x00,0x11]
cmp.l #17, %d1
