# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -filetype=obj %s -o %t
# RUN: llvm-readobj --sections --section-data %t | FileCheck %s

# A NeXT .even aligns the location counter to a two-byte boundary and fills
# any byte of padding with zero. .word emits 16-bit big-endian expressions.
.byte 0xaa
.even
aligned:
.word 0x1234, 0xabcd
.word after_words-aligned
after_words:
.even
.word 0x5678

# CHECK: Name: .text (1)
# CHECK: SectionData (
# CHECK-NEXT: 0000: AA001234 ABCD0006 5678
