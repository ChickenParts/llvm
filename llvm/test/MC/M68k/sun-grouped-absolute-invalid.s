# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

# Grouping does not make an incomplete expression or missing closing
# parenthesis acceptable.
# ERR: error:
move.l (0x020c0000+),%d0
# ERR: error: expected )
move.l ((0x020c0000+0),%a0,%d0
