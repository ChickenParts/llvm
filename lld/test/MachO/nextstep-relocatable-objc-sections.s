# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/objc.s -o %t/objc.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/external.s -o %t/external.o
# RUN: ld64.lld -arch m68k -r -o %t/partial.o %t/objc.o
# RUN: ld64.lld -arch m68k -r -o %t/partial2.o %t/partial.o
# RUN: llvm-readobj --file-headers --sections --section-data --relocations --symbols %t/partial2.o | FileCheck %s --check-prefix=PARTIAL
# RUN: ld64.lld -arch m68k -static -e _start -o %t/final %t/partial2.o %t/external.o
# RUN: llvm-readobj --sections --section-data --relocations --symbols %t/final | FileCheck %s --check-prefix=FINAL
# RUN: llvm-nm --format=posix -n %t/final | FileCheck %s --check-prefix=FINAL-NM
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/bogus.s -o %t/bogus.o
# RUN: not ld64.lld -arch m68k -r -o %t/bogus-partial.o %t/bogus.o 2>&1 | FileCheck %s --check-prefix=REJECT-SEGMENT

# Legacy NeXT Objective-C metadata in __OBJC uses ordinary sections. Keep
# their alignment, attributes, symbols, and local/external relocations through
# repeated partial links, then consume those relocations in a final link.
# PARTIAL: FileType: Relocatable (0x1)
# PARTIAL: Name: __symbols
# PARTIAL: Segment: __OBJC
# PARTIAL: Alignment: 2
# PARTIAL: NoDeadStrip (0x100000)
# PARTIAL: SectionData (
# PARTIAL-NEXT: 0000: 00000018 00000000 11223344
# PARTIAL: Name: __module_info
# PARTIAL: Segment: __OBJC
# PARTIAL: Alignment: 2
# PARTIAL: NoDeadStrip (0x100000)
# PARTIAL: SectionData (
# PARTIAL-NEXT: 0000: 0000000C 00000000 55667788
# PARTIAL: Name: __image_info
# PARTIAL: Segment: __OBJC
# PARTIAL: Alignment: 0
# PARTIAL: SectionData (
# PARTIAL-NEXT: 0000: 01020304 05060708
# PARTIAL: Section __symbols {
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} __module_info
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} _external_metadata_target
# PARTIAL: Section __module_info {
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} __symbols
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} _external_metadata_target
# PARTIAL: Name: _objc_symbols
# PARTIAL: Name: _objc_module
# PARTIAL: Name: _external_metadata_target
# FINAL: Name: __symbols
# FINAL: Segment: __OBJC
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
# FINAL: Name: _objc_symbols
# FINAL: Name: _objc_module
# FINAL: Name: _external_metadata_target
# FINAL-NM-DAG: _objc_symbols S 6000 0
# FINAL-NM-DAG: _objc_module S 600c 0
# FINAL-NM-DAG: _external_metadata_target D 4000 0
# REJECT-SEGMENT: M68k NeXTSTEP -r does not support section __BOGUS,__metadata

#--- objc.s
.section __TEXT,__text,regular,pure_instructions
.globl _start
_start:
.long .Lobjc_module
.long _external_metadata_target
rts

.section __OBJC,__symbols,regular,no_dead_strip
.p2align 2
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
.Lobjc_image:
.long 0x01020304
.long 0x05060708

#--- external.s
.section __DATA,__data,regular
.globl _external_metadata_target
_external_metadata_target:
.long 0xaabbccdd

#--- bogus.s
.section __BOGUS,__metadata,regular
.long 0
