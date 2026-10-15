# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s

# Parenthesized arithmetic must retain the usual CPU check for a displacement
# outside the signed 16-bit range.
# CHECK: error: invalid operand for instruction
movel a5@((0x0+0x0200d000)),d1
