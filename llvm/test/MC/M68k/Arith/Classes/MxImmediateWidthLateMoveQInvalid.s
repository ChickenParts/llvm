# RUN: not llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t.o 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# A forward-resolved value in MOVEQ's opcode field must be width-checked.
# ERR: immediate operand out of range
moveq #late_byte,%d0
.set late_byte,256
