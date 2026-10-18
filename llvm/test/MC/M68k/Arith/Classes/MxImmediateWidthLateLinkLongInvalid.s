# RUN: not llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t.o 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# LINK.L's direct extension field must reject a late value wider than 32 bits.
# ERR: immediate operand out of range
link.l %a4,#late_long
.set late_long,4294967296
