# RUN: llvm-mc -triple=m68k-next-nextstep -show-encoding %s \
# RUN:   | FileCheck %s

# Bare FPU aliases remain ordinary symbols outside Sun FMOVEM mask parsing.
# CHECK: move.l fpc, %d0
move.l fpc,%d0
