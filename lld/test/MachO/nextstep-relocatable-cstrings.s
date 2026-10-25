# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main.s -o %t/main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/provider.s -o %t/provider.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/unused.s -o %t/unused.o
# RUN: llvm-ar rcs %t/libstrings.a %t/provider.o %t/unused.o
# RUN: ld64.lld -arch m68k -r -o %t/partial.o %t/main.o %t/libstrings.a
# RUN: llvm-readobj --file-headers --sections --section-data --relocations --symbols %t/partial.o | FileCheck %s --check-prefix=PARTIAL --implicit-check-not=_unused_archive_symbol
# RUN: llvm-nm --format=posix -n %t/partial.o | FileCheck %s --check-prefix=PARTIAL-NM
# RUN: ld64.lld -arch m68k -r -o %t/partial2.o %t/partial.o
# RUN: llvm-readobj --file-headers --sections --section-data --relocations --symbols %t/partial2.o | FileCheck %s --check-prefix=PARTIAL --implicit-check-not=_unused_archive_symbol
# RUN: llvm-nm --format=posix -n %t/partial2.o | FileCheck %s --check-prefix=PARTIAL-NM
# RUN: ld64.lld -arch m68k -static -e _start -o %t/direct %t/main.o %t/libstrings.a
# RUN: ld64.lld -arch m68k -static -e _start -o %t/chained %t/partial2.o
# RUN: llvm-nm --format=posix -n %t/direct | FileCheck %s --check-prefix=DIRECT-NM
# RUN: llvm-nm --format=posix -n %t/chained | FileCheck %s --check-prefix=CHAINED-NM
# RUN: llvm-objdump --macho --syms --section=__TEXT,__text %t/direct > %t/direct.out
# RUN: llvm-objdump --macho --section=__TEXT,__cstring %t/direct >> %t/direct.out
# RUN: FileCheck %s --check-prefix=DIRECT < %t/direct.out
# RUN: llvm-objdump --macho --syms --section=__TEXT,__text %t/chained > %t/chained.out
# RUN: llvm-objdump --macho --section=__TEXT,__cstring %t/chained >> %t/chained.out
# RUN: FileCheck %s --check-prefix=CHAINED < %t/chained.out
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/malformed.s -o %t/malformed.o
# RUN: not ld64.lld -arch m68k -r -o %t/malformed-partial.o %t/malformed.o 2>&1 | FileCheck %s --check-prefix=MALFORMED
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/category-check.s -o %t/category-check.o
# RUN: ld64.lld -arch m68k -r -no_objc_relative_method_lists --check-category-conflicts -o %t/category-partial.o %t/category-check.o
# RUN: ld64.lld -arch m68k -r -no_objc_relative_method_lists -o %t/category-partial2.o %t/category-partial.o
# RUN: llvm-readobj --sections --section-data --relocations --symbols %t/category-partial2.o | FileCheck %s --check-prefix=CATEGORY-PARTIAL
# RUN: llvm-nm --format=posix -n %t/category-partial.o | FileCheck %s --check-prefix=CATEGORY-NM
# RUN: llvm-nm --format=posix -n %t/category-partial2.o | FileCheck %s --check-prefix=CATEGORY-NM
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/category-check.s --defsym BAD_CSTRING_OFFSET=1 -o %t/category-bad-offset.o
# RUN: not ld64.lld -arch m68k -r -no_objc_relative_method_lists --check-category-conflicts -o %t/category-bad-offset-partial.o %t/category-bad-offset.o 2>&1 | FileCheck %s --check-prefix=CATEGORY-BOUNDS
# RUN: not ld64.lld -arch m68k -r -no_objc_relative_method_lists -objc_category_merging -o %t/category-merged.o %t/category-check.o 2>&1 | FileCheck %s --check-prefix=CATEGORY-MERGE
# RUN: yaml2obj %t/regular-cstring.yaml -o %t/regular-cstring.o
# RUN: not ld64.lld -arch m68k -r -o %t/mismatched.o %t/main.o %t/regular-cstring.o 2>&1 | FileCheck %s --check-prefix=TYPE

# M68k NeXTSTEP -r preserves cstring bytes without coalescing duplicate
# literals. Its one output section retains maximum input alignment, and symbol
# offsets and local/external relocations continue to address the same bytes.
# The archive member containing _unused_archive_symbol must remain lazy.
# PARTIAL: FileType: Relocatable (0x1)
# PARTIAL: Name: __cstring
# PARTIAL: Segment: __TEXT
# PARTIAL: Size: 0x30
# PARTIAL: Alignment: 2
# PARTIAL: Type: CStringLiterals (0x2)
# PARTIAL: SectionData (
# PARTIAL: 0000: 70726566 69786669 78007075 626C6963
# PARTIAL: 0010: 00647570 6C696361 74650064 75706C69
# PARTIAL: 0020: 63617465 00000000 61726368 69766500
# PARTIAL: Relocations [
# PARTIAL: Section __text {
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} __cstring
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} __cstring
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} __cstring
# PARTIAL-DAG: 0xC 0 2 1 GENERIC_RELOC_VANILLA 0 _archive_literal
# PARTIAL: Name: _main_public
# PARTIAL: Name: _archive_literal
# PARTIAL-NM-DAG: .Lliteral s [[#%x,LITERAL:]] 0
# PARTIAL-NM-DAG: .Lsuffix s [[#%x,LITERAL+6]] 0
# PARTIAL-NM-DAG: _main_public S [[#%x,LITERAL+10]] 0
# PARTIAL-NM-DAG: .Lduplicate0 s [[#%x,LITERAL+17]] 0
# PARTIAL-NM-DAG: .Lduplicate1 s [[#%x,LITERAL+27]] 0
# PARTIAL-NM-DAG: _archive_literal S [[#%x,LITERAL+40]] 0
# DIRECT-NM-DAG: .Lliteral s [[#%x,DIRECT_LITERAL:]] 0
# DIRECT-NM-DAG: .Lsuffix s [[#%x,DIRECT_LITERAL+6]] 0
# CHAINED-NM-DAG: .Lliteral s [[#%x,CHAINED_LITERAL:]] 0
# CHAINED-NM-DAG: .Lsuffix s [[#%x,CHAINED_LITERAL+6]] 0
# DIRECT: Contents of (__TEXT,__text) section
# DIRECT: {{[0-9a-f]+[ 	]+}}[[#%x,LITREF:]] [[#%x,SFXREF:]] [[#%x,PUBREF:]] [[#%x,ARCHREF:]]
# DIRECT: SYMBOL TABLE:
# DIRECT-DAG: [[#%x,LITREF]] l     O __TEXT,__cstring .Lliteral
# DIRECT-DAG: [[#%x,SFXREF]] l     O __TEXT,__cstring .Lsuffix
# DIRECT-DAG: [[#%x,PUBREF]] g     O __TEXT,__cstring _main_public
# DIRECT-DAG: [[#%x,ARCHREF]] g     O __TEXT,__cstring _archive_literal
# DIRECT: Contents of (__TEXT,__cstring) section
# DIRECT: [[#%x,LITREF]] prefixfix
# DIRECT: [[#%x,PUBREF]] public
# DIRECT: [[#%x,ARCHREF]] archive
# CHAINED: Contents of (__TEXT,__text) section
# CHAINED: {{[0-9a-f]+[ 	]+}}[[#%x,LITREF:]] [[#%x,SFXREF:]] [[#%x,PUBREF:]] [[#%x,ARCHREF:]]
# CHAINED: SYMBOL TABLE:
# CHAINED-DAG: [[#%x,LITREF]] l     O __TEXT,__cstring .Lliteral
# CHAINED-DAG: [[#%x,SFXREF]] l     O __TEXT,__cstring .Lsuffix
# CHAINED-DAG: [[#%x,PUBREF]] g     O __TEXT,__cstring _main_public
# CHAINED-DAG: [[#%x,ARCHREF]] g     O __TEXT,__cstring _archive_literal
# CHAINED: Contents of (__TEXT,__cstring) section
# CHAINED: [[#%x,LITREF]] prefixfix
# CHAINED: [[#%x,PUBREF]] public
# CHAINED: [[#%x,ARCHREF]] archive
# MALFORMED: string is not null terminated
# TYPE: M68k NeXTSTEP -r cannot combine section __TEXT,__cstring with inconsistent section types
# CATEGORY-MERGE: M68k NeXTSTEP -r does not support Objective-C category merging
# CATEGORY-BOUNDS: offset is outside the section
# CATEGORY-PARTIAL: Name: __objc_methname
# CATEGORY-PARTIAL: Segment: __TEXT
# CATEGORY-PARTIAL: SectionData (
# CATEGORY-PARTIAL-NEXT: 0000: 70726566 69786669 7800
# CATEGORY-PARTIAL: Name: __objc_const
# CATEGORY-PARTIAL: SectionData (
# CATEGORY-PARTIAL-NEXT: 0000: 00000000 00000000 0000003C 00000000
# CATEGORY-PARTIAL-NEXT: 0010: 00000000 00000000 00000000 00000020
# CATEGORY-PARTIAL-NEXT: 0020: 0000000C 00000002 0000000E 00000000
# CATEGORY-PARTIAL-NEXT: 0030: 00000000 00000014 00000000 00000000
# CATEGORY-PARTIAL: Section __objc_const {
# CATEGORY-PARTIAL-DAG: 0x28 0 2 0 GENERIC_RELOC_VANILLA 0 __objc_methname
# CATEGORY-PARTIAL-DAG: 0x34 0 2 0 GENERIC_RELOC_VANILLA 0 __objc_methname
# CATEGORY-NM-DAG: .Lprefix_name s [[#%x,PREFIX:]] 0
# CATEGORY-NM-DAG: .Lsuffix_name s [[#%x,PREFIX+6]] 0

#--- main.s
.section __TEXT,__text,regular,pure_instructions
.globl _start
_start:
  .long .Lliteral
  .long .Lsuffix
  .long _main_public
  .long _archive_literal
  rts
.section __TEXT,__cstring,cstring_literals
.Lliteral:
.ascii "prefix"
.Lsuffix:
.asciz "fix"
.globl _main_public
_main_public:
.asciz "public"
.Lduplicate0:
.asciz "duplicate"
.Lduplicate1:
.asciz "duplicate"

#--- provider.s
.section __TEXT,__cstring,cstring_literals
.p2align 2
.globl _archive_literal
_archive_literal:
.asciz "archive"

#--- unused.s
.section __TEXT,__cstring,cstring_literals
.globl _unused_archive_symbol
_unused_archive_symbol:
.asciz "unused"

#--- malformed.s
.section __TEXT,__cstring,cstring_literals
.ascii "unterminated"

#--- category-check.s
.section __DATA,__objc_catlist,regular,no_dead_strip
.long _test_category

.section __DATA,__objc_const
.globl _test_category
_test_category:
.long .Lcategory_name
.long _OBJC_CLASS_$_Missing
.long _test_methods
.long 0
.long 0
.long 0
.long 0
.long 32

.globl _test_methods
_test_methods:
.long 12
.long 2
.ifdef BAD_CSTRING_OFFSET
.long .Lprefix_name + 100
.else
.long .Lprefix_name
.endif
.long 0
.long 0
.long .Lsuffix_name
.long 0
.long 0

.section __TEXT,__objc_classname,cstring_literals
.Lcategory_name:
.asciz "LocalCategory"
.section __TEXT,__objc_methname,cstring_literals
.Lprefix_name:
.ascii "prefix"
.Lsuffix_name:
.asciz "fix"

.subsections_via_symbols

#--- regular-cstring.yaml
--- !mach-o
IsLittleEndian: false
FileHeader:
  magic: 0xFEEDFACE
  cputype: 6
  cpusubtype: 2
  filetype: 1
  ncmds: 2
  sizeofcmds: 148
  flags: 0
LoadCommands:
  - cmd: LC_SEGMENT
    cmdsize: 124
    segname: __TEXT
    vmaddr: 0
    vmsize: 1
    fileoff: 176
    filesize: 1
    maxprot: 7
    initprot: 5
    nsects: 1
    flags: 0
    Sections:
      - sectname: __cstring
        segname: __TEXT
        addr: 0
        size: 1
        offset: 176
        align: 0
        reloff: 0
        nreloc: 0
        flags: 0
        reserved1: 0
        reserved2: 0
        content: '00'
  - cmd: LC_SYMTAB
    cmdsize: 24
    symoff: 177
    nsyms: 0
    stroff: 177
    strsize: 0
...
