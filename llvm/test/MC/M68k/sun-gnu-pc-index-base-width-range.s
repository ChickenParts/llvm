# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=PARSE

# Explicit widths describe physical extension fields. Reject values beyond
# signed displacement range and unsigned field bit-pattern range rather than
# silently truncating them.
# PARSE: error: invalid operand for instruction
jmp pc@(65536:w,d0)
# PARSE: error: invalid operand for instruction
jmp pc@(4294967296:l,d0)
