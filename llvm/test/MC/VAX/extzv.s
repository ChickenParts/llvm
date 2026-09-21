# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s
# RUN: echo '0xef 0x51 0x52 0x53 0x54' | llvm-mc -triple=vax-unknown-elf -disassemble | FileCheck %s --check-prefix=DIS
# RUN: echo '0xef 0x8f 0x80 0x00 0x00 0x00 0x8f 0x80 0x53 0x54' | llvm-mc -triple=vax-unknown-elf -disassemble | FileCheck %s --check-prefix=IMM

# GNU as independently confirms position has longword width, size byte width.
extzv %r1, %r2, %r3, %r4
# CHECK: encoding: [0xef,0x51,0x52,0x53,0x54]
# DIS: extzv %r1, %r2, %r3, %r4
extzv $128, $128, %r3, %r4
# CHECK: encoding: [0xef,0x8f,0x80,0x00,0x00,0x00,0x8f,0x80,0x53,0x54]
# IMM: extzv $128, $-128, %r3, %r4
