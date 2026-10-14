# RUN: llvm-mc -triple=m68k -mcpu=M68040 -m68k-register-prefix-optional \
# RUN:   -show-encoding %s | FileCheck %s

# Bare optional-prefix pairs encode identically to the canonical spelling.
# CHECK: muls.l %d1, %d1:%d0
# CHECK-SAME: encoding: [0x4c,0x01,0x0c,0x01]
muls.l d1, d1:d0
# CHECK: muls.l %d1, %d1:%d0
# CHECK-SAME: encoding: [0x4c,0x01,0x0c,0x01]
muls.l %d1, %d1:%d0

# The pair parser must leave ordinary scalar MULS operands available.
# CHECK: muls.l %d1, %d0
# CHECK-SAME: encoding: [0x4c,0x01,0x08,0x00]
muls.l d1, d0

# Bare optional-prefix divide pairs also match the canonical pair encoding.
# CHECK: divsl.l (%a1), %d1:%d0
# CHECK-SAME: encoding: [0x4c,0x51,0x08,0x01]
divsl.l (%a1), d1:d0
# CHECK: divsl.l (%a1), %d1:%d0
# CHECK-SAME: encoding: [0x4c,0x51,0x08,0x01]
divsl.l (%a1), %d1:%d0
