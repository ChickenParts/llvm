# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/common.s -o %t/common.o
# RUN: ld64.lld -arch m68k -r -o %t/partial.o %t/common.o
# RUN: llvm-nm --format=posix %t/partial.o | FileCheck %s --check-prefix=COMMON
# RUN: llvm-readobj --relocations %t/partial.o | FileCheck %s --check-prefix=RELOC
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/definition.s -o %t/definition.o
# RUN: ld64.lld -arch m68k -static -e _entry -o %t/final %t/partial.o %t/definition.o
# RUN: llvm-readobj --sections --section-data --symbols %t/final | FileCheck %s --check-prefix=FINAL

# COMMON: _tentative C 8 0
# RELOC: GENERIC_RELOC_VANILLA
# RELOC-SAME: _tentative
# FINAL: Name: __data
# FINAL: 0000: 00004004 12345678
# FINAL: Name: _tentative
# FINAL: Type: Section (0xE)

#--- common.s
.section __TEXT,__text
.globl _entry
_entry:
  rts
.section __DATA,__data
.long _tentative
.comm _tentative,8,4

#--- definition.s
.section __DATA,__data
.globl _tentative
_tentative:
  .long 0x12345678
