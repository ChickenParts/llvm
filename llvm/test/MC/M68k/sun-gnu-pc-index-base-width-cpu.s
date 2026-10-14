# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68010 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# Full-format base displacements require M68020.
# ERR: error: invalid operand for instruction
jmp pc@(6:w,d0)
