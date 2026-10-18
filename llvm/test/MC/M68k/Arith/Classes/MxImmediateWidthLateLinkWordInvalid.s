# RUN: not llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t.o 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# LINK.W's direct extension field must reject a late value wider than 16 bits.
# ERR: immediate operand out of range
link.w %a3,#late_word
.equ late_word,65536
