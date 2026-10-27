# REQUIRES: m68k
# Regression for https://github.com/ChickenParts/llvm/issues/262
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/main.s -o %t/main.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/second.s -o %t/second.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/provider.s -o %t/provider.o
# RUN: ld64.lld -arch m68k -r %t/main.o %t/second.o -o %t/partial.o
# RUN: llvm-readobj --sections --section-data --relocations %t/partial.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-nm --format=posix -n %t/partial.o | FileCheck %s --check-prefix=SYMS
# RUN: ld64.lld -arch m68k -r %t/partial.o -o %t/partial2.o
# RUN: llvm-readobj --sections --section-data --relocations %t/partial2.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-nm --format=posix -n %t/partial2.o | FileCheck %s --check-prefix=SYMS
# RUN: ld64.lld -arch m68k -static -e _start %t/main.o %t/second.o %t/provider.o -o %t/direct
# RUN: ld64.lld -arch m68k -static -e _start %t/partial2.o %t/provider.o -o %t/final
# RUN: llvm-readobj --sections %t/final | FileCheck %s --check-prefix=FINAL-SECTION
# RUN: llvm-objdump --macho --syms --section=__TEXT,__text %t/direct | FileCheck %s --check-prefix=FINAL
# RUN: llvm-objdump --macho --syms --section=__TEXT,__text %t/final | FileCheck %s --check-prefix=FINAL
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/malformed.s -o %t/malformed.o
# RUN: not ld64.lld -arch m68k -r %t/malformed.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=MALFORMED
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/bad-reloc.s -o %t/bad-reloc.o
# RUN: not ld64.lld -arch m68k -r %t/bad-reloc.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD-RELOC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/bad-offset.s -o %t/bad-offset.o
# RUN: not ld64.lld -arch m68k -r %t/bad-offset.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD-OFFSET
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/end.s -o %t/end.o
# RUN: not ld64.lld -arch m68k -r %t/end.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=END
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/end-ref.s -o %t/end-ref.o
# RUN: not ld64.lld -arch m68k -r %t/end-ref.o %t/end.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=END
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/private-end.s -o %t/private-end.o
# RUN: not ld64.lld -arch m68k -r %t/private-end.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=PRIVATE-END
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/private-end-ref.s -o %t/private-end-ref.o
# RUN: not ld64.lld -arch m68k -r %t/private-end-ref.o %t/private-end.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=PRIVATE-END
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/private-local.s -o %t/private-local.o
# RUN: llvm-readobj --symbols %t/private-local.o | FileCheck %s --check-prefix=LOCAL-INPUT
# RUN: ld64.lld -arch m68k -r %t/private-local.o -o %t/private-local-partial.o
# RUN: llvm-nm %t/private-local-partial.o | FileCheck %s --check-prefix=LOCAL-OUTPUT --allow-empty
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/low.s -o %t/low.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/low-main.s -o %t/low-main.o
# RUN: ld64.lld -arch m68k -r %t/low-main.o %t/low.o -o %t/low-partial.o
# RUN: llvm-readobj --sections %t/low-partial.o | FileCheck %s --check-prefix=LOW-ALIGN
# RUN: ld64.lld -arch m68k -static -e _start %t/low-partial.o -o %t/low-final
# RUN: llvm-objdump --macho --syms --section=__TEXT,__text %t/low-final | FileCheck %s --check-prefix=LOW-FINAL

# PARTIAL: Name: __literal16
# PARTIAL: Segment: __TEXT
# PARTIAL: Size: 0x30
# PARTIAL: Alignment: 5
# PARTIAL: Type: 16ByteLiterals (0xE)
# PARTIAL: 0000: 01020304 05060708 090A0B0C 0D0E0F10
# PARTIAL: 0010: 00000000 00000000 00000000 00000000
# PARTIAL: 0020: 01020304 05060708 090A0B0C 0D0E0F10
# PARTIAL: Section __text {
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} __literal16
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} _second16
# PARTIAL-DAG: GENERIC_RELOC_VANILLA {{.*}} _provider
# SYMS-DAG: _first16 S [[#%x,A:]] 0
# SYMS-DAG: _inside16 S [[#%x,A+4]] 0
# SYMS-DAG: _second16 S [[#%x,A+32]] 0
# FINAL-SECTION: Name: __literals
# FINAL-SECTION: Segment: __TEXT
# FINAL-SECTION: Type: Regular (0x0)
# FINAL: Contents of (__TEXT,__text) section
# FINAL: {{[0-9a-f]+[ \t]+}}[[#%x,A:]] [[#%x,B:]] [[#%x,C:]] [[#%x,D:]]
# FINAL: SYMBOL TABLE:
# FINAL-DAG: {{0*}}[[#%x,A]] g {{.*}} _first16
# FINAL-DAG: {{0*}}[[#%x,B]] g {{.*}} _inside16
# FINAL-DAG: {{0*}}[[#%x,C]] g {{.*}} _second16
# FINAL-DAG: {{0*}}[[#%x,D]] g {{.*}} _provider
# MALFORMED: literal section __TEXT,__literal16 size is not a multiple of 16
# BAD-RELOC: contains relocations, which is unsupported
# BAD-OFFSET: offset is outside the section
# END: symbol _end16 has an offset outside literal section __TEXT,__literal16
# PRIVATE-END: symbol l_end16 has an offset outside literal section __TEXT,__literal16
# LOCAL-INPUT: Name: l_local_end16
# LOCAL-OUTPUT-NOT: l_local_end16
# LOW-ALIGN: Name: __literal16
# LOW-ALIGN: Alignment: 2
# LOW-FINAL: Contents of (__TEXT,__text) section
# LOW-FINAL: {{[0-9a-f]+[ \t]+}}[[#%x,LOWREF:]]
# LOW-FINAL: SYMBOL TABLE:
# LOW-FINAL: {{0*}}[[#%x,LOWREF-1]] g {{.*}} _low16

#--- main.s
.text
.globl _start
_start:
.long _first16
.long _inside16
.long _second16
.long _provider
rts
.section __TEXT,__literal16,16byte_literals
.p2align 4
.globl _first16
_first16:
.long 0x01020304
.globl _inside16
_inside16:
.long 0x05060708, 0x090a0b0c, 0x0d0e0f10
.subsections_via_symbols
#--- second.s
.section __TEXT,__literal16,16byte_literals
.p2align 5
.globl _second16
_second16:
.long 0x01020304, 0x05060708, 0x090a0b0c, 0x0d0e0f10
#--- provider.s
.text
.globl _provider
_provider:
rts
#--- malformed.s
.section __TEXT,__literal16,16byte_literals
.long 1
#--- bad-reloc.s
.section __TEXT,__literal16,16byte_literals
.long _external
#--- bad-offset.s
.section __TEXT,__literal16,16byte_literals
L_literal16:
.long 1, 2, 3, 4
.text
.long L_literal16 + 16
#--- end.s
.section __TEXT,__literal16,16byte_literals
.long 1, 2, 3, 4
.globl _end16
_end16:
#--- end-ref.s
.text
.long _end16
#--- private-end.s
.section __TEXT,__literal16,16byte_literals
.long 1, 2, 3, 4
.globl l_end16
l_end16:
#--- private-end-ref.s
.text
.long l_end16
#--- private-local.s
.section __TEXT,__literal16,16byte_literals
.long 1, 2, 3, 4
l_local_end16:
#--- low.s
.section __TEXT,__literal16,16byte_literals
.p2align 2
.globl _low16
_low16:
.long 1, 2, 3, 4
#--- low-main.s
.text
.globl _start
_start:
.long _low16 + 1
rts
