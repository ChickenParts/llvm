# RUN: not llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.o 2>&1 \
# RUN:   | FileCheck %s --check-prefix=RANGE

# A backward displacement below the signed word limit is diagnosed instead
# of truncated.
.Lfar_backward:
.space 32768
fbge.w .Lfar_backward

# RANGE: error: PC-relative displacement out of range
