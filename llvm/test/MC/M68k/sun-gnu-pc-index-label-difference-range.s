# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o /dev/null 2>&1 \
# RUN:   | FileCheck %s

# A literal PC-index displacement remains subject to the signed brief range.
# CHECK: error: PC-relative displacement out of range

.text
LI:
        movew pc@(L-LI-2:b,d1:l:2),d6
        .space 130
L:
