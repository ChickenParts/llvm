# RUN: not llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t.o 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# Forward absolute expressions pass operand parsing, then must be checked when
# the assembler resolves their immediate fixups.
# ERR: immediate operand out of range
move.w #late_set,%d0
.set late_set,65536
