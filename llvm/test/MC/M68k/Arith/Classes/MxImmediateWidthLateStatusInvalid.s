# RUN: not llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t.o 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# ANDI/ORI to SR stores the immediate directly in the instruction stream.
# ERR: immediate operand out of range
ori.w #late_status,%sr
.set late_status,65536
