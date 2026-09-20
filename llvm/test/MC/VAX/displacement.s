# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=vax-unknown-elf %s | llvm-mc -triple=vax-unknown-elf -show-encoding | FileCheck %s

# Encodings cross-checked against GNU VAX binutils 2.45. Exercise both loads
# and stores at each signed displacement width boundary, plus MOVL source order.
movl -128(%ap), %r0
# CHECK: movl -128(%ap), %r0 {{.*}} encoding: [0xd0,0xac,0x80,0x50]
movl %r1, 127(%fp)
# CHECK: movl %r1, 127(%fp) {{.*}} encoding: [0xd0,0x51,0xad,0x7f]
movl -129(%sp), %r2
# CHECK: movl -129(%sp), %r2 {{.*}} encoding: [0xd0,0xce,0x7f,0xff,0x52]
movl %r3, 128(%r4)
# CHECK: movl %r3, 128(%r4) {{.*}} encoding: [0xd0,0x53,0xc4,0x80,0x00]
movl -32768(%r5), %r6
# CHECK: movl -32768(%r5), %r6 {{.*}} encoding: [0xd0,0xc5,0x00,0x80,0x56]
movl %r7, 32767(%r8)
# CHECK: movl %r7, 32767(%r8) {{.*}} encoding: [0xd0,0x57,0xc8,0xff,0x7f]
movl -32769(%r9), %r10
# CHECK: movl -32769(%r9), %r10 {{.*}} encoding: [0xd0,0xe9,0xff,0x7f,0xff,0xff,0x5a]
movl %r11, 32768(%ap)
# CHECK: movl %r11, 32768(%ap) {{.*}} encoding: [0xd0,0x5b,0xec,0x00,0x80,0x00,0x00]
movl 0(%fp), %r0
# CHECK: movl 0(%fp), %r0 {{.*}} encoding: [0xd0,0xad,0x00,0x50]
movl %r1, %r2
# CHECK: movl %r1, %r2 {{.*}} encoding: [0xd0,0x51,0x52]
movl $42, %r3
# CHECK: movl $42, %r3 {{.*}} encoding: [0xd0,0x2a,0x53]
movl -2147483648(%r12), %r0
# CHECK: movl -2147483648(%ap), %r0 {{.*}} encoding: [0xd0,0xec,0x00,0x00,0x00,0x80,0x50]
movl %r1, 2147483647(%r13)
# CHECK: movl %r1, 2147483647(%fp) {{.*}} encoding: [0xd0,0x51,0xed,0xff,0xff,0xff,0x7f]
movl $-1, %r4
# CHECK: movl $-1, %r4 {{.*}} encoding: [0xd0,0x8f,0xff,0xff,0xff,0xff,0x54]
movl $128, %r5
# CHECK: movl $128, %r5 {{.*}} encoding: [0xd0,0x8f,0x80,0x00,0x00,0x00,0x55]
