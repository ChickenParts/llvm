# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t
# RUN: llvm-objdump -d %t | FileCheck %s --check-prefix=DIS

# GNU VAX encodes each operand in its own general-mode slot.
addl2 %r0, %sp
# ENC: encoding: [0xc0,0x50,0x5e]
# DIS: addl2 %r0, %sp
addl2 %r2, (%r1)
# ENC: encoding: [0xc0,0x52,0x61]
# DIS: addl2 %r2, (%r1)
subl2 %r2, 4(%r1)
# ENC: encoding: [0xc2,0x52,0xa1,0x04]
# DIS: subl2 %r2, 4(%r1)
mull2 %r2, (%r1)
# ENC: encoding: [0xc4,0x52,0x61]
# DIS: mull2 %r2, (%r1)
addl3 (%r1), %r2, %r3
# ENC: encoding: [0xc1,0x61,0x52,0x53]
# DIS: addl3 (%r1), %r2, %r3
subl3 %r1, (%r2), %r3
# ENC: encoding: [0xc3,0x51,0x62,0x53]
# DIS: subl3 %r1, (%r2), %r3
mull3 %r1, %r2, (%r3)
# ENC: encoding: [0xc5,0x51,0x52,0x63]
# DIS: mull3 %r1, %r2, (%r3)
cmpl (%r1), %r2
# ENC: encoding: [0xd1,0x61,0x52]
# DIS: cmpl (%r1), %r2
cmpl %r1, (%r2)
# ENC: encoding: [0xd1,0x51,0x62]
# DIS: cmpl %r1, (%r2)
bicl2 $0x04000000, %r0
# ENC: encoding: [0xca,0x8f,0x00,0x00,0x00,0x04,0x50]
# DIS: bicl2 $67108864, %r0
