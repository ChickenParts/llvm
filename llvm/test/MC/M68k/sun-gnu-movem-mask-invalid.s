# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 -show-encoding %s \
# RUN:   2>&1 | FileCheck %s

# A literal mask must fit the 16-bit extension word.
# CHECK: error: expected a 16-bit MOVEM mask
moveml #0x10000,a0@-
