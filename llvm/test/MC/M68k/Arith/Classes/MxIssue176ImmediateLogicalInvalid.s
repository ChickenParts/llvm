# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s

# CHECK-COUNT-8: error:
# CHECK-NOT: error:

# ORI is immediate-only and cannot write an address register.
oril d0, d1
orib #1, a0

# Immediate EOR may select EORI, but its destination constraints still apply.
eorl #1, a0
eorl d0, a0
eorw #1, ccr
eorl #1, sr
oril #1
eorl #1,
