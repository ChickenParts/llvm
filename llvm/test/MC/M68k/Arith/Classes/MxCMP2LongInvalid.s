# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s \
# RUN:   2>&1 | FileCheck %s

# CMP2 uses a control effective address; immediate operands are illegal.
# The immediate marker is rejected while parsing CMP2's control EA.
# CHECK: error: unexpected token parsing operands
cmp2l #1,d0
