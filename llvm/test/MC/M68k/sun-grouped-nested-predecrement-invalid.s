# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

# Nested grouped constants after the pre-decrement marker remain malformed.
# ERR: error:
move.l -((4)),%d0
