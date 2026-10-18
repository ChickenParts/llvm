# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s

# CHECK-COUNT-16: error:
# CHECK-NOT: error:

# Immediate logical values must fit the encoded field, signed or unsigned.
andib #256,d0
andib #-129,d1
andiw #65536,d2
andiw #-32769,d3
andil #4294967296,d4
andil #-2147483649,d5
orib #256,d0
orib #-129,d1
oriw #65536,d2
oriw #-32769,d3
oril #4294967296,d4
oril #-2147483649,d5
orib #256,a0@

# Immediate logical destinations are data-alterable memory or Dn, not An,
# PC-relative operands, or sources that are not immediate constants.
andib #1,a0
oril #1,4(pc)
oriw d0,d1
