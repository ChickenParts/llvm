# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

# Grouped constants after the pre-decrement marker are malformed. They must
# not be reinterpreted as positive absolute addresses.
# ERR: error:
move.l -(4),%d0
# ERR: error:
move.l -((4)),%d0
