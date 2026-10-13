# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 -show-encoding %s \
# RUN:   2>&1 | FileCheck %s

# Scaled indexing is available only on M68020 and later.
# CHECK: error: scale other than 1 requires M68020
movew pc@(6:b,d1:l:2),d6
