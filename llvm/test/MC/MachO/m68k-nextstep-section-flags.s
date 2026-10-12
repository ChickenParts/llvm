// RUN: llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %s -o %t.nextstep.o
// RUN: llvm-readobj --sections --section-data %t.nextstep.o | FileCheck %s --check-prefix=NEXT
// RUN: llvm-mc -triple=m68k-apple-darwin-macho -mcpu=M68040 -filetype=obj %s -o %t.darwin.o
// RUN: llvm-readobj --sections --section-data %t.darwin.o | FileCheck %s --check-prefix=DARWIN

// The NeXTSTEP object must omit instruction attributes from the serialized
// flags, while code alignment still uses NOP fill. The neighboring Darwin
// target retains its normal Mach-O instruction attributes.
// NEXT: Name: __text (
// NEXT: Type: Regular (0x0)
// NEXT-NEXT: Attributes [ (0x0)
// NEXT-NEXT: ]
// NEXT: SectionData (
// NEXT-NEXT: 0000: 4E714E71 4E75
// DARWIN: Name: __text (
// DARWIN: Type: Regular (0x0)
// DARWIN-NEXT: Attributes [ (0x800004)
// DARWIN-NEXT: PureInstructions (0x800000)
// DARWIN-NEXT: SomeInstructions (0x4)
// DARWIN-NEXT: ]
// DARWIN: SectionData (
// DARWIN-NEXT: 0000: 4E714E71 4E75

.text
  nop
  .p2align 2
  rts
