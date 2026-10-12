// RUN: %clang --target=m68k-next-nextstep -mcpu=M68020 -c -x assembler-with-cpp %s -o %t.o
// RUN: llvm-readobj --sections --section-data --symbols %t.o | FileCheck %s
// RUN: llvm-nm -g --defined-only %t.o | FileCheck %s --check-prefix=DEF

// CHECK: Name: __text
// CHECK: SectionData (
// CHECK-NEXT: 0000: 203C1234 56784E75 702A4E75
// DEF-DAG: _xfer
// DEF-DAG: _fixmul

#define CAT(a, b) a##b
#define ENTRY(name) .globl CAT(_, name); CAT(_, name):
#define ENTRY_WITH_EMPTY_TAIL(name) .globl CAT(_, name); CAT(_, name): ;

ENTRY(xfer)
  move.l #0x12345678, %d0
  rts
ENTRY_WITH_EMPTY_TAIL(fixmul)
  moveq #42, %d0
  rts
