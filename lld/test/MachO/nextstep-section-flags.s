# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/input.s -o %t/input.o
# RUN: llvm-readobj --sections %t/input.o | FileCheck %s --check-prefix=INPUT
# RUN: ld64.lld -arch m68k -r -o %t/partial.o %t/input.o
# RUN: llvm-readobj --sections %t/partial.o | FileCheck %s --check-prefix=PARTIAL --implicit-check-not=PureInstructions --implicit-check-not=SomeInstructions
# RUN: ld64.lld -arch m68k -static -e _start -o %t/final %t/input.o
# RUN: llvm-readobj --sections %t/final | FileCheck %s --check-prefix=FINAL --implicit-check-not=PureInstructions --implicit-check-not=SomeInstructions --implicit-check-not='Name: __debug_info'

# INPUT-LABEL: Name: __text (
# INPUT: Type: Regular (0x0)
# INPUT-NEXT: Attributes [ (0x800004)
# INPUT-NEXT: PureInstructions (0x800000)
# INPUT-NEXT: SomeInstructions (0x4)

# PARTIAL-LABEL: Name: __text (
# PARTIAL: Type: Regular (0x0)
# PARTIAL-NEXT: Attributes [ (0x0)
# PARTIAL-NEXT: ]
# PARTIAL-LABEL: Name: __bss (
# PARTIAL: Type: ZeroFill (0x1)
# PARTIAL-LABEL: Name: __debug_info (
# PARTIAL: Type: Regular (0x0)
# PARTIAL: Attributes [ (0x20001)
# PARTIAL: Debug (0x20000)
# PARTIAL: LocReloc (0x1)

# FINAL-LABEL: Name: __text (
# FINAL: Type: Regular (0x0)
# FINAL-NEXT: Attributes [ (0x0)
# FINAL-NEXT: ]
# FINAL-LABEL: Name: __bss (
# FINAL: Type: ZeroFill (0x1)

#--- input.s
.section __TEXT,__text,regular,pure_instructions
.globl _start
_start:
  nop
  .p2align 2
  rts
.section __DATA,__data
  .long 0x12345678
.zerofill __DATA,__bss,_bss,4,2
.section __DWARF,__debug_info,regular,debug
  .long _start
