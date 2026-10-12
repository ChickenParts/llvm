| RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -filetype=obj %s -o %t.o
| RUN: llvm-readobj --sections --section-data --symbols %t.o | FileCheck %s

| The NeXT assembler uses vertical bars for comments and semicolons to
| separate statements, including the historical `.globl name; name:` form.
| CHECK: Name: __text
| CHECK: SectionData (
| CHECK-NEXT: 0000: 203C1234 56784E75
| CHECK: Name: _entry

.text
.globl _entry; _entry:
  move.l #0x12345678, %d0
  rts
