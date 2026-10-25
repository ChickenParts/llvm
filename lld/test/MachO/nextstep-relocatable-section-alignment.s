# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main.s -o %t/main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/external.s -o %t/external.o
# RUN: ld64.lld -arch m68k -r -o %t/partial.o %t/main.o
# RUN: llvm-readobj --file-headers --sections --section-data --relocations --symbols %t/partial.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-nm --format=posix -n %t/partial.o | FileCheck %s --check-prefix=PARTIAL-NM
# RUN: ld64.lld -arch m68k -r -o %t/partial2.o %t/partial.o
# RUN: llvm-readobj --file-headers --sections --section-data --relocations --symbols %t/partial2.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-nm --format=posix -n %t/partial2.o | FileCheck %s --check-prefix=PARTIAL-NM
# RUN: ld64.lld -arch m68k -static -e _start -o %t/final %t/partial2.o %t/external.o
# RUN: llvm-readobj --sections --section-data --relocations --symbols %t/final | FileCheck %s --check-prefix=FINAL
# RUN: llvm-nm --format=posix -n %t/final | FileCheck %s --check-prefix=FINAL-NM

# M68k NeXTSTEP MH_OBJECT output keeps high-alignment sections correctly
# aligned in the file and in section addresses, while carrying their bytes and
# local/external relocations through repeated partial and final links.
# PARTIAL: FileType: Relocatable (0x1)
# PARTIAL: Name: __symbols
# PARTIAL: Segment: __OBJC
# PARTIAL: Address: 0x20
# PARTIAL: Offset: 432
# PARTIAL: Alignment: 4
# PARTIAL: NoDeadStrip (0x100000)
# PARTIAL: SectionData (
# PARTIAL-NEXT: 0000: 0000002C 00000000 11223344
# PARTIAL: Name: __module_info
# PARTIAL: Segment: __OBJC
# PARTIAL: Address: 0x2C
# PARTIAL: Alignment: 2
# PARTIAL: NoDeadStrip (0x100000)
# PARTIAL: SectionData (
# PARTIAL-NEXT: 0000: 00000020 00000000 55667788
# PARTIAL: Name: __image_info
# PARTIAL: Segment: __OBJC
# PARTIAL: SectionData (
# PARTIAL-NEXT: 0000: 01020304 05060708
# PARTIAL: Section __symbols {
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} _external_metadata_target
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} __module_info
# PARTIAL: Section __module_info {
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} _external_metadata_target
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} __symbols
# PARTIAL: Name: _objc_symbols
# PARTIAL: Name: _objc_module
# PARTIAL: Name: _external_metadata_target
# PARTIAL-NM-DAG: _objc_symbols S 20 0
# PARTIAL-NM-DAG: _objc_module S 2c 0
# FINAL: Name: __symbols
# FINAL: Segment: __OBJC
# FINAL: Alignment: 4
# FINAL: SectionData (
# FINAL-NEXT: 0000: 0000600C 00004000 11223344
# FINAL: Name: __module_info
# FINAL: Segment: __OBJC
# FINAL: SectionData (
# FINAL-NEXT: 0000: 00006000 00004000 55667788
# FINAL: Name: __image_info
# FINAL: Segment: __OBJC
# FINAL: SectionData (
# FINAL-NEXT: 0000: 01020304 05060708
# FINAL: Relocations [
# FINAL-NEXT: ]
# FINAL-NM-DAG: _objc_symbols S 6000 0
# FINAL-NM-DAG: _objc_module S 600c 0
# FINAL-NM-DAG: _external_metadata_target D 4000 0

#--- main.s
.section __TEXT,__text,regular,pure_instructions
.globl _start
_start:
.long .Lobjc_module
.long _external_metadata_target
rts

.section __OBJC,__symbols,regular,no_dead_strip
.p2align 4
.Lobjc_symbols:
.globl _objc_symbols
_objc_symbols:
.long .Lobjc_module
.long _external_metadata_target
.long 0x11223344

.section __OBJC,__module_info,regular,no_dead_strip
.p2align 2
.Lobjc_module:
.globl _objc_module
_objc_module:
.long .Lobjc_symbols
.long _external_metadata_target
.long 0x55667788

.section __OBJC,__image_info,regular
.long 0x01020304
.long 0x05060708

#--- external.s
.section __DATA,__data,regular
.globl _external_metadata_target
_external_metadata_target:
.long 0xaabbccdd
