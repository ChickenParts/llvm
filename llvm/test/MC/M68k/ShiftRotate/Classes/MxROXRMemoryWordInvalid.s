# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 -show-encoding %s \
# RUN:   2>&1 | FileCheck %s --check-prefix=ERR

# Memory ROXR only has a word-sized form; PC-relative memory is not an
# alterable destination.
# ERR-COUNT-3: error:
roxrb a0@
roxrl a0@
roxrw pc@(4)
