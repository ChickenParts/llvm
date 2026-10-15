# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

# Pre-decrement cannot be combined with an outer displacement.
# ERR: error:
move.l -(4,%a0),%d0
