# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/defs.s -o %t/defs.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/use.s -o %t/use.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/storage.s -o %t/storage.o
# RUN: ld64.lld -arch m68k -r -o %t/partial.o %t/defs.o %t/use.o 2>&1 | FileCheck --allow-empty %s --check-prefix=NO-WARNING
# RUN: llvm-readobj --symbols --relocations %t/partial.o | FileCheck %s --check-prefix=PARTIAL
# RUN: ld64.lld -arch m68k -static -e _entry -o %t/final %t/partial.o %t/storage.o
# RUN: llvm-objdump --macho --disassemble --symbolize-operands %t/final | FileCheck %s --check-prefix=FINAL
# RUN: llvm-readobj --sections --section-data --symbols %t/final | FileCheck %s --check-prefix=FINAL-DATA

# NO-WARNING-NOT: Option `-r'
# PARTIAL: GENERIC_RELOC_VANILLA
# PARTIAL-SAME: _private_fn
# PARTIAL: Name: _private_fn
# PARTIAL: PrivateExtern
# PARTIAL: Name: _private_common
# PARTIAL: PrivateExtern
# PARTIAL: Value: 0x4
# FINAL: _entry:
# FINAL: bsr.l $fffffffc
# FINAL: rts
# FINAL-DATA: Name: __data
# FINAL-DATA: 0000: 00004004 12345678
# FINAL-DATA: Name: _private_common

#--- defs.s
.section __TEXT,__text
.private_extern _private_fn
_private_fn:
  rts
.private_extern _private_common
.comm _private_common,4,4

#--- use.s
.section __TEXT,__text
.globl _entry
_entry:
  bsr.w _private_fn
  rts
.section __DATA,__data
  .long _private_common

#--- storage.s
.section __DATA,__data
.private_extern _private_common
_private_common:
  .long 0x12345678
