# RUN: not llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t.o 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# Forward .equ values must also be checked after object fixups are resolved.
# ERR: immediate operand out of range
sub.l #late_equ,%d1
.equ late_equ,4294967296
