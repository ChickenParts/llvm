# RUN: split-file %s %t
# RUN: not llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj \
# RUN:   %t/word-near.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj \
# RUN:   %t/word-edge.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj \
# RUN:   %t/word-positive.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj \
# RUN:   %t/long-near.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj \
# RUN:   %t/long-edge.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj \
# RUN:   %t/long-positive.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -filetype=obj \
# RUN:   %t/macho-positive-overflow.s -o /dev/null 2>&1 \
# RUN:   | FileCheck %s --check-prefix=MACHO

# Resolved symbol differences must be checked after layout. The :w/:l
# instruction sizes (6/8 bytes) are included so each expression has exactly
# the stated value. Test both the nearest negative overflow and the lowest
# value accepted by the generic width+1 check that previously truncated.
# RANGE: error: Sun PC base displacement out of range
# RANGE-NOT: Assertion failed
#--- word-near.s
word_start:
jmp pc@(word_end-word_start-32775:w,d0)
word_end:
#--- word-edge.s
word_start:
jmp pc@(word_end-word_start-65542:w,d0)
word_end:
#--- word-positive.s
word_start:
jmp pc@(word_end-word_start+65530:w,d0)
word_end:
#--- long-near.s
long_start:
jmp pc@(long_end-long_start-2147483657:l,d0)
long_end:
#--- long-edge.s
long_start:
jmp pc@(long_end-long_start-4294967304:l,d0)
long_end:
#--- long-positive.s
long_start:
jmp pc@(long_end-long_start+4294967288:l,d0)
long_end:

# A Mach-O local section relocation stores the target section offset in the
# field. Diagnose a value too large for :w rather than hitting the generic
# fixup assertion after the writer adjustment.
# MACHO: error: Sun PC base displacement out of range
# MACHO-NOT: Assertion failed
#--- macho-positive-overflow.s
.data
.space 65536
target:
.text
jmp pc@(target:w,d0)
