# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -show-encoding -show-inst %s | FileCheck %s
# GNU address-register destinations select address arithmetic, not the data
# operations that define CCR. Word sources are sign extended to 32 bits.
# CHECK: encoding: [0x9b,0xd0]
# CHECK: <MCInst #{{[0-9]+}} SUB32aj
sub.l (%a0), %a5
# CHECK: encoding: [0xdb,0xd0]
# CHECK: <MCInst #{{[0-9]+}} ADD32aj
add.l (%a0), %a5
# CHECK: encoding: [0xbb,0xd0]
# CHECK: <MCInst #{{[0-9]+}} CMPA32j
cmp.l (%a0), %a5
# CHECK: encoding: [0x9a,0xd0]
# CHECK: <MCInst #{{[0-9]+}} SUBA16j
sub.w (%a0), %a5
# CHECK: encoding: [0xda,0xd0]
# CHECK: <MCInst #{{[0-9]+}} ADDA16j
add.w (%a0), %a5
# CHECK: encoding: [0xba,0xd0]
# CHECK: <MCInst #{{[0-9]+}} CMPA16j
cmp.w (%a0), %a5
# CHECK: encoding: [0x9d,0xce]
# CHECK: <MCInst #{{[0-9]+}} SUB32ar
suba.l %fp, %fp
# CHECK: encoding: [0x93,0xc0]
sub.l %d0, %a1
# CHECK: encoding: [0xd3,0xc0]
add.l %d0, %a1
# CHECK: encoding: [0xb3,0xc0]
cmp.l %d0, %a1
# CHECK: encoding: [0x92,0xca]
sub.w %a2, %a1
# CHECK: encoding: [0xb8,0xc3]
cmp.w %d3, %a4
# CHECK: encoding: [0xb2,0xca]
cmp.w %a2, %a1
# CHECK: encoding: [0x9a,0xe8,0x00,0x04]
sub.w 4(%a0), %a5
# CHECK: encoding: [0xbb,0xe8,0x00,0x04]
cmp.l 4(%a0), %a5
# CHECK: encoding: [0x20,0x16]
move.l (%fp), %d0
# CHECK: encoding: [0xd2,0x87]
add.l %d7, %d1
# CHECK: encoding: [0x92,0x80]
sub.l %d0, %d1
# CHECK: encoding: [0xb4,0x40]
cmp.w %d0, %d2
# CHECK: encoding: [0x9b,0xd8]
sub.l (%a0)+, %a5
# CHECK: encoding: [0xdb,0xe0]
add.l -(%a0), %a5
# CHECK: encoding: [0xba,0xd8]
cmp.w (%a0)+, %a5
# CHECK: encoding: [0xd6,0xfc,0x00,0x09]
add.w #9, %a3
# CHECK: encoding: [0x96,0xfc,0x00,0x09]
sub.w #9, %a3
# CHECK: encoding: [0xb6,0xfc,0x00,0x09]
cmp.w #9, %a3
# CHECK: encoding: [0xd7,0xfc,0x00,0x00,0x00,0x09]
add.l #9, %a3
# CHECK: encoding: [0x97,0xfc,0x00,0x00,0x00,0x09]
sub.l #9, %a3
# CHECK: encoding: [0xb7,0xfc,0x00,0x00,0x00,0x09]
cmp.l #9, %a3
