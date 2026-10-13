# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 \
# RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 \
# RUN:   -show-inst %s | FileCheck %s --check-prefix=INST

# Historical ADD/SUB select address arithmetic for an address-register
# destination. ADDA/SUBA do not define CCR, unlike ADD/SUB to data registers.
# ENC: encoding: [0xd3,0xc7]
addl d7,a1
# ENC: encoding: [0xd1,0xca]
addl a2,a0
# ENC: encoding: [0xd8,0xc3]
addw d3,a4
# ENC: encoding: [0x95,0xc2]
subl d2,a2
# SUBA.W immediate is supported by the canonical backend as well.
# ENC: encoding: [0x96,0xfc,0x00,0x07]
subw #7,a3

# Historical CMP uses CMPI for immediate-to-data destinations and CMPA for
# address-register destinations. Check the selected MC opcodes as well as the
# bytes so the address arithmetic path retains its distinct CCR behavior.
# ENC: encoding: [0x0c,0x42,0xff,0xf0]
cmpw #65520,d2
# ENC: encoding: [0x0c,0x42,0xaa,0xa0]
cmpw #43680,d2
# ENC: encoding: [0xb0,0xfc,0x00,0x01]
cmpw #1,a0
# ENC: encoding: [0xb3,0xc0]
cmpl d0,a1
# ENC: encoding: [0xb1,0xfc,0x00,0x00,0x00,0x01]
cmpl #1,a0

# Canonical syntax retains its existing data-register operations.
# ENC: encoding: [0xd2,0x87]
add.l %d7,%d1
# ENC: encoding: [0x92,0x80]
sub.l %d0,%d1
# ENC: encoding: [0xb4,0x40]
cmp.w %d0,%d2

# INST: <MCInst #{{[0-9]+}} ADD32ar
# INST: <MCInst #{{[0-9]+}} ADD32ar
# INST: <MCInst #{{[0-9]+}} ADDA16d
# INST: <MCInst #{{[0-9]+}} SUB32ar
# INST: <MCInst #{{[0-9]+}} SUBA16ai
# INST: <MCInst #{{[0-9]+}} CMP16di
# INST: <MCInst #{{[0-9]+}} CMP16di
# INST: <MCInst #{{[0-9]+}} CMPA16i
# INST: <MCInst #{{[0-9]+}} CMPA32rr
# INST: <MCInst #{{[0-9]+}} CMPA32i
# INST: <MCInst #{{[0-9]+}} ADD32dd
# INST: <MCInst #{{[0-9]+}} SUB32dd
# INST: <MCInst #{{[0-9]+}} CMP16dr
