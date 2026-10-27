# REQUIRES: m68k
# Regression for https://github.com/ChickenParts/llvm/issues/260
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main.s -o %t/main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/second.s -o %t/second.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/provider.s -o %t/provider.o
# RUN: ld64.lld -arch m68k -r %t/main.o %t/second.o -o %t/partial.o
# RUN: llvm-readobj --sections --section-data --relocations %t/partial.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-nm --format=posix -n %t/partial.o | FileCheck %s --check-prefix=SYMS
# RUN: ld64.lld -arch m68k -r %t/partial.o -o %t/partial2.o
# RUN: llvm-readobj --sections --section-data --relocations %t/partial2.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-nm --format=posix -n %t/partial2.o | FileCheck %s --check-prefix=SYMS
# RUN: ld64.lld -arch m68k -static -e _start %t/main.o %t/second.o %t/provider.o -o %t/direct
# RUN: ld64.lld -arch m68k -static -e _start %t/partial2.o %t/provider.o -o %t/final
# RUN: llvm-objdump --macho --syms --section=__TEXT,__text %t/direct | FileCheck %s --check-prefix=FINAL
# RUN: llvm-objdump --macho --syms --section=__TEXT,__text %t/final | FileCheck %s --check-prefix=FINAL
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/malformed4.s -o %t/malformed4.o
# RUN: not ld64.lld -arch m68k -r %t/malformed4.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=MALFORMED4
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/malformed8.s -o %t/malformed8.o
# RUN: not ld64.lld -arch m68k -r %t/malformed8.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=MALFORMED8
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/bad-reloc.s -o %t/bad-reloc.o
# RUN: not ld64.lld -arch m68k -r %t/bad-reloc.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD-RELOC
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/bad-offset.s -o %t/bad-offset.o
# RUN: not ld64.lld -arch m68k -r %t/bad-offset.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD-OFFSET
# RUN: yaml2obj %t/conflict.yaml -o %t/conflict.o
# RUN: not ld64.lld -arch m68k -r %t/main.o %t/conflict.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=CONFLICT
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/unsupported.s -o %t/unsupported.o
# RUN: not ld64.lld -arch m68k -r %t/unsupported.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=UNSUPPORTED
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/end4.s -o %t/end4.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/end8.s -o %t/end8.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/end-ref.s -o %t/end-ref.o
# RUN: not ld64.lld -arch m68k -r %t/end4.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=END4
# RUN: not ld64.lld -arch m68k -r %t/end8.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=END8
# RUN: not ld64.lld -arch m68k -r %t/end-ref.o %t/end4.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=END4
# RUN: not ld64.lld -arch m68k -static -e _start %t/end-ref.o %t/end4.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=FINAL-END
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/private-end4.s -o %t/private-end4.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/private-end8.s -o %t/private-end8.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/private-end-ref.s -o %t/private-end-ref.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/private-end-ref8.s -o %t/private-end-ref8.o
# RUN: not ld64.lld -arch m68k -r %t/private-end4.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=PRIVATE-END4
# RUN: not ld64.lld -arch m68k -r %t/private-end8.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=PRIVATE-END8
# RUN: not ld64.lld -arch m68k -r %t/private-end-ref.o %t/private-end4.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=PRIVATE-END4
# RUN: not ld64.lld -arch m68k -r %t/private-end-ref8.o %t/private-end8.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=PRIVATE-END8
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/private-local.s -o %t/private-local.o
# RUN: llvm-readobj --symbols %t/private-local.o | FileCheck %s --check-prefix=PRIVATE-LOCAL-INPUT
# RUN: ld64.lld -arch m68k -r %t/private-local.o -o %t/private-local-partial.o
# RUN: llvm-nm %t/private-local-partial.o | FileCheck %s --check-prefix=PRIVATE-LOCAL-OUTPUT --allow-empty
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/low.s -o %t/low.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/low-main.s -o %t/low-main.o
# RUN: ld64.lld -arch m68k -r %t/low-main.o %t/low.o -o %t/low-partial.o
# RUN: llvm-readobj --sections %t/low-partial.o | FileCheck %s --check-prefix=LOW-ALIGN
# RUN: ld64.lld -arch m68k -static -e _start %t/low-partial.o -o %t/low-final
# RUN: llvm-objdump --macho --syms --section=__TEXT,__text %t/low-final | FileCheck %s --check-prefix=LOW-FINAL

# PARTIAL: Name: __literal4
# PARTIAL: Segment: __TEXT
# PARTIAL: Size: 0x14
# PARTIAL: Alignment: 4
# PARTIAL: Type: 4ByteLiterals (0x3)
# PARTIAL: 0000: 11223344 55667788 00000000 00000000
# PARTIAL: 0010: 11223344
# PARTIAL: Name: __literal8
# PARTIAL: Segment: __TEXT
# PARTIAL: Size: 0x28
# PARTIAL: Alignment: 5
# PARTIAL: Type: 8ByteLiterals (0x4)
# PARTIAL: 0000: 01020304 05060708 11121314 15161718
# PARTIAL: 0010: 00000000 00000000 00000000 00000000
# PARTIAL: 0020: 01020304 05060708
# PARTIAL: Relocations [
# PARTIAL: Section __text {
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} __literal4
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} __literal8
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} _provider
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} _second4
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} _second8
# SYMS-DAG: _first4 S [[#%x,A:]] 0
# SYMS-DAG: _inside4 S [[#%x,A+4]] 0
# SYMS-DAG: _second4 S [[#%x,A+16]] 0
# SYMS-DAG: _first8 S [[#%x,B:]] 0
# SYMS-DAG: _inside8 S [[#%x,B+8]] 0
# SYMS-DAG: _second8 S [[#%x,B+32]] 0
# FINAL: Contents of (__TEXT,__text) section
# FINAL: {{[0-9a-f]+[ \t]+}}[[#%x,A:]] [[#%x,B:]] [[#%x,C:]] [[#%x,D:]]
# FINAL: {{[0-9a-f]+[ \t]+}}[[#%x,E:]] [[#%x,F:]]
# FINAL: SYMBOL TABLE:
# FINAL-DAG: [[#%x,A]] g {{.*}} _first4
# FINAL-DAG: [[#%x,B]] g {{.*}} _first8
# FINAL-DAG: [[#%x,C]] g {{.*}} _provider
# FINAL-DAG: [[#%x,D]] g {{.*}} _inside4
# FINAL-DAG: [[#%x,E]] g {{.*}} _second4
# FINAL-DAG: [[#%x,F]] g {{.*}} _second8
# MALFORMED4: literal section __TEXT,__literal4 size is not a multiple of 4
# MALFORMED8: literal section __TEXT,__literal8 size is not a multiple of 8
# BAD-RELOC: contains relocations, which is unsupported
# BAD-OFFSET: offset is outside the section
# CONFLICT: cannot combine section __TEXT,__literal4 with inconsistent section types
# UNSUPPORTED: does not support section __TEXT,__literal16 of type 14
# END4: symbol _end_literal has an offset outside literal section __TEXT,__literal4
# END8: symbol _end_literal8 has an offset outside literal section __TEXT,__literal8
# FINAL-END: offset is outside the section
# PRIVATE-END4: symbol l_end4 has an offset outside literal section __TEXT,__literal4
# PRIVATE-END8: symbol l_end8 has an offset outside literal section __TEXT,__literal8
# PRIVATE-LOCAL-INPUT: Name: l_local_end
# PRIVATE-LOCAL-OUTPUT-NOT: l_local_end
# LOW-ALIGN: Name: __literal4
# LOW-ALIGN: Alignment: 1
# LOW-FINAL: Contents of (__TEXT,__text) section
# LOW-FINAL: {{[0-9a-f]+[ \t]+}}[[#%x,LOWREF:]]
# LOW-FINAL: SYMBOL TABLE:
# LOW-FINAL: [[#%x,LOWREF-1]] g {{.*}} _low_literal

#--- main.s
.text
.globl _start
_start:
.long _first4
.long _first8
.long _provider
.long _inside4
.long _second4
.long _second8
rts
.section __TEXT,__literal4,4byte_literals
.p2align 2
.globl _first4
_first4:
.long 0x11223344
.globl _inside4
_inside4:
.long 0x55667788
.section __TEXT,__literal8,8byte_literals
.p2align 3
.globl _first8
_first8:
.long 0x01020304, 0x05060708
.globl _inside8
_inside8:
.long 0x11121314, 0x15161718
.subsections_via_symbols
#--- second.s
.section __TEXT,__literal4,4byte_literals
.p2align 4
.globl _second4
_second4:
.long 0x11223344
.section __TEXT,__literal8,8byte_literals
.p2align 5
.globl _second8
_second8:
.long 0x01020304, 0x05060708
#--- provider.s
.text
.globl _provider
_provider:
rts
#--- malformed4.s
.section __TEXT,__literal4,4byte_literals
.byte 1
#--- malformed8.s
.section __TEXT,__literal8,8byte_literals
.long 1
#--- bad-reloc.s
.section __TEXT,__literal4,4byte_literals
.long _external
#--- bad-offset.s
.section __TEXT,__literal4,4byte_literals
L_literal:
.long 1
.text
.long L_literal + 4
#--- unsupported.s
.section __TEXT,__literal16,16byte_literals
.long 1, 2, 3, 4
#--- end4.s
.section __TEXT,__literal4,4byte_literals
.long 0x12345678
.globl _end_literal
_end_literal:
#--- end8.s
.section __TEXT,__literal8,8byte_literals
.long 1, 2
.globl _end_literal8
_end_literal8:
#--- end-ref.s
.text
.globl _start
_start:
.long _end_literal
rts
#--- private-end4.s
.section __TEXT,__literal4,4byte_literals
.long 1
.globl l_end4
l_end4:
#--- private-end8.s
.section __TEXT,__literal8,8byte_literals
.long 1, 2
.globl l_end8
l_end8:
#--- private-end-ref.s
.text
.globl _start
_start:
.long l_end4
rts
#--- private-end-ref8.s
.text
.globl _start
_start:
.long l_end8
rts
#--- private-local.s
.section __TEXT,__literal4,4byte_literals
.long 1
l_local_end:
#--- low.s
.section __TEXT,__literal4,4byte_literals
.p2align 1
.globl _low_literal
_low_literal:
.long 0x12345678
#--- low-main.s
.text
.globl _start
_start:
.long _low_literal + 1
rts
#--- conflict.yaml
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
    vmsize: 4
    fileoff: 176
    filesize: 4
    maxprot: 7
    initprot: 5
    nsects: 1
    flags: 0
    Sections:
      - sectname: __literal4
        segname: __TEXT
        addr: 0
        size: 4
        offset: 176
        align: 2
        reloff: 0
        nreloc: 0
        flags: 0
        reserved1: 0
        reserved2: 0
        content: '00000000'
  - cmd: LC_SYMTAB
    cmdsize: 24
    symoff: 180
    nsyms: 0
    stroff: 180
    strsize: 0
...
