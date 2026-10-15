# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

# The unprefixed spelling was rejected before grouped-absolute recognition;
# keep using the explicit register spelling for register-indirect addressing.
# ERR: error:
move.l (a0),%d0
