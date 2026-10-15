# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s

# The additional grouping does not make an incomplete displacement valid.
# CHECK: error:
movel a0@((15*4)+),d0
