# RUN: llvm-mc -triple=m68k -mcpu=M68010 -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k -mcpu=M68010 -filetype=obj %s -o %t
# RUN: llvm-objdump --mcpu=M68010 -d %t | FileCheck %s --check-prefix=DIS

# Explicit absolute-word selection has a signed 16-bit extension. Unqualified
# constants continue to select PEA's existing absolute-long form.
# ENC: pea $65:w
# ENC-SAME: encoding: [0x48,0x78,0x00,0x65]
pea 0x65:w
# ENC: pea $8000:w
# ENC-SAME: encoding: [0x48,0x78,0x80,0x00]
pea 0x8000:w
# ENC: pea $ffff:w
# ENC-SAME: encoding: [0x48,0x78,0xff,0xff]
pea 0xffff:w
# ENC: pea $1234
# ENC-SAME: encoding: [0x48,0x79,0x00,0x00,0x12,0x34]
pea 0x1234

# DIS: pea $65:w
# DIS: pea $8000:w
# DIS: pea $ffff:w
# DIS: pea $1234
