# RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s

# Legacy Sun/GNU mnemonics provide context for bare register pairs.
# CHECK: muls.l %d1, %d1:%d0
# CHECK-SAME: encoding: [0x4c,0x01,0x0c,0x01]
mulsl d1, d1:d0
# `divsl` is the legacy alias for the 64-bit `divs.l` pair operation.
# CHECK: divs.l (%a1), %d1:%d0
# CHECK-SAME: encoding: [0x4c,0x51,0x0c,0x01]
divsl a1@, d1:d0
