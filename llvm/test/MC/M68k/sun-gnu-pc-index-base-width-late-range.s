# RUN: not llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj %s \
# RUN:   -o %t.o 2>&1 | FileCheck %s

# These symbol differences cannot be evaluated while parsing. They resolve to
# the first value below the signed range for each field width and must still
# be rejected after section layout, rather than truncated by a generic data
# fixup. The instruction sizes (6 bytes for :w, 8 bytes for :l) are accounted
# for in the constants so the resolved values are exactly -65536 and
# -4294967296.
# CHECK: error: Sun PC base displacement out of range
word_start:
jmp pc@(word_end-word_start-65542:w,d0)
word_end:
# CHECK: error: Sun PC base displacement out of range
long_start:
jmp pc@(long_end-long_start-4294967304:l,d0)
long_end:
