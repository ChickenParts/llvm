# RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# Address registers are not data sources, PC-relative EAs are not destinations,
# and Dn direct is limited to integer-long/single FMOVE formats.
# ERR-COUNT-11: error: invalid operand for instruction
fmove.s %fp0, 4(%pc)
fmove.d %fp1, 4(%pc)
fmove.x %fp2, 4(%pc)
fmove.s %a0, %fp0
fmove.d %a1, %fp1
fmove.x %a2, %fp2
fmove.s %fp0, %a0
fmove.x %fp1, %a1
fmove.d %d0, %fp0
fmove.x %d1, %fp1
fmove.d %fp0, %d0

