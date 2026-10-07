# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/start.s -o %t/start.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/defs.s -o %t/defs.o
# RUN: ld64.lld -arch m68k -r -o %t/partial.o %t/defs.o %t/start.o
# RUN: llvm-readobj --file-headers --sections --section-data --relocations --symbols %t/partial.o | FileCheck %s --check-prefix=OBJECT
# RUN: llvm-objdump --macho --reloc %t/partial.o | FileCheck %s --check-prefix=RELOC
# RUN: ld64.lld -arch m68k -r -o %t/partial2.o %t/partial.o
# RUN: llvm-readobj --file-headers --sections --section-data --relocations --symbols %t/partial2.o | FileCheck %s --check-prefix=OBJECT
# RUN: llvm-objdump --macho --reloc %t/partial2.o | FileCheck %s --check-prefix=RELOC
# RUN: ld64.lld -arch m68k -static -e _start -o %t/final %t/partial2.o
# RUN: llvm-readobj --file-headers --sections --section-data --symbols %t/final | FileCheck %s --check-prefix=FINAL
# RUN: llvm-objdump --macho --disassemble --symbolize-operands %t/final | FileCheck %s --check-prefix=DISASSEMBLY

# OBJECT: FileType: Relocatable (0x1)
# OBJECT: Name: __text
# OBJECT: Segment: __TEXT
# OBJECT: RelocationCount: 2
# OBJECT: Name: __fvmlib_init0
# OBJECT: Size: 0x0
# OBJECT: Name: __fvmlib_init1
# OBJECT: Size: 0x0
# OBJECT: Name: __const
# OBJECT: Segment: __DATA
# OBJECT: Name: __data
# OBJECT: Alignment: 3
# OBJECT: SectionData (
# OBJECT-NEXT: 0000: 7F000000 00000000 12345678
# OBJECT: Relocations [
# OBJECT: GENERIC_RELOC_VANILLA
# OBJECT-SAME: _defined
# OBJECT: GENERIC_RELOC_VANILLA
# OBJECT-SAME: __data
# OBJECT: Name: _defined
# OBJECT: Name: _start
# RELOC: 00000006 True long True 0 False _defined
# RELOC: 0000000a False long False 0 False 5 (__DATA,__data)
# FINAL: FileType: Executable (0x2)
# FINAL: Name: __text
# FINAL: 0000: 4E714E75 61FFFFFF FFFC0000 40104E75
# FINAL: Name: _local_data
# FINAL: Name: _start
# FINAL: Name: _defined
# DISASSEMBLY: _start:
# DISASSEMBLY: bsr.l $fffffffc
# DISASSEMBLY: rts

#--- start.s
.section __TEXT,__text
.p2align 2
.globl _start
_start:
  bsr.w _defined+2
  .long _local_data
  rts
.section __DATA,__data
.byte 0x7f
.balign 8
_local_data:
  .long 0x12345678
.section __TEXT,__fvmlib_init0,regular
.balign 4
.globl __fvmlib_init0
__fvmlib_init0:
.section __TEXT,__fvmlib_init1,regular
.balign 4
.globl __fvmlib_init1
__fvmlib_init1:

#--- defs.s
.section __TEXT,__text
.globl _defined
_defined:
  nop
  rts
.section __DATA,__const
.long 0
