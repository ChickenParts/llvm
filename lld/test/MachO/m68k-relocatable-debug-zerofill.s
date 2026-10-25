# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/first.s -o %t/first.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/second.s -o %t/second.o
# RUN: ld64.lld -arch m68k -r -o %t/partial.o %t/first.o %t/second.o
# RUN: llvm-readobj --sections --section-data --relocations --symbols %t/partial.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-nm --format=posix -n %t/partial.o | FileCheck %s --check-prefix=PARTIAL-NM
# RUN: ld64.lld -arch m68k -r -o %t/partial2.o %t/partial.o
# RUN: llvm-readobj --sections --section-data --relocations --symbols %t/partial2.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-nm --format=posix -n %t/partial2.o | FileCheck %s --check-prefix=PARTIAL-NM
# RUN: ld64.lld -arch m68k -static -e _start -o %t/final %t/partial2.o
# RUN: llvm-readobj --sections --section-data --relocations --symbols %t/final | FileCheck %s --check-prefix=FINAL --implicit-check-not='ExtReloc (0x2)' --implicit-check-not='LocReloc (0x1)'
# RUN: llvm-nm --format=posix -n %t/final | FileCheck %s --check-prefix=FINAL-NM

# The intermediate object must retain debug payload and its relocations, while
# assigning stable offsets to real S_ZEROFILL sections and retaining tentative
# commons as N_UNDF symbols. The final link then resolves both zero-fill and
# common symbols into their respective output sections.
# PARTIAL: Name: __text
# PARTIAL: Name: __data
# PARTIAL: Name: __bss
# PARTIAL: Address: 0x10
# PARTIAL: Size: 0x18
# PARTIAL: Offset: 0
# PARTIAL: Type: ZeroFill (0x1)
# PARTIAL: Name: __debug_addr
# PARTIAL: RelocationCount: 2
# PARTIAL: Attributes [ (0x20001)
# PARTIAL: SectionData (
# PARTIAL: 0000: 00000000 00000020
# PARTIAL: Section __debug_addr {
# PARTIAL-NEXT: 0x0 0 2 0 GENERIC_RELOC_VANILLA 0 __text
# PARTIAL-NEXT: 0x4 0 2 0 GENERIC_RELOC_VANILLA 0 __bss
# PARTIAL-NEXT: }
# PARTIAL-DAG: Name: _start
# PARTIAL-DAG: Name: _zero_a
# PARTIAL-DAG: Name: _zero_b
# PARTIAL-DAG: Name: _second
# PARTIAL-DAG: Name: _tentative
# PARTIAL-DAG: Type: Undef (0x0)
# PARTIAL-DAG: Flags [ (0x400)
# PARTIAL-DAG: Value: 0x10
# PARTIAL-NM-DAG: _zero_a B 10 0
# PARTIAL-NM-DAG: _zero_b B 20 0
# FINAL: Name: __text
# FINAL: SectionData (
# FINAL-NEXT: 0000: 00004020 4E75
# FINAL: Name: __data
# FINAL: SectionData (
# FINAL-NEXT: 0000: 00004030
# FINAL: Name: __common
# FINAL: Size: 0x10
# FINAL: Type: ZeroFill (0x1)
# FINAL: Name: __bss
# FINAL: Size: 0x18
# FINAL: Type: ZeroFill (0x1)
# FINAL: Relocations [
# FINAL-NEXT: ]
# FINAL-DAG: Name: _zero_a
# FINAL-DAG: Name: _zero_b
# FINAL-DAG: Name: _tentative
# FINAL-NM-DAG: _zero_a B 4020 0
# FINAL-NM-DAG: _zero_b B 4030 0
# FINAL-NM-DAG: _tentative S 4010 0

#--- first.s
.section __TEXT,__text,regular,pure_instructions
.globl _start
_start:
  .long _zero_a
  rts
.section __DATA,__data
.long _zero_b
.section __DWARF,__debug_addr,regular,debug
.long _start
.globl _zero_a
.zerofill __DATA,__bss,_zero_a,4,2
.comm _tentative,4,2

#--- second.s
.section __TEXT,__text,regular,pure_instructions
.globl _second
_second:
.section __DWARF,__debug_addr,regular,debug
.long _zero_b
.globl _zero_b
.zerofill __DATA,__bss,_zero_b,8,4
.comm _tentative,16,4
