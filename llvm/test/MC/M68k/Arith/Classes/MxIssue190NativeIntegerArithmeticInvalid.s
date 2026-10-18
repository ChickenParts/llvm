# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s

# CHECK-COUNT-7: error:
# CHECK-NOT: error:

# Immediate arithmetic fields reject values outside their encoded widths.
addib #256,d0
subiw #-32769,d1
addi.l #4294967296,d2

# Quick immediates and destinations follow the architectural restrictions.
subqw #0,0(a0)
subqw #1,4(pc)
subqb #1,a0

# EORI cannot write an address register directly.
eoril #1,a0
