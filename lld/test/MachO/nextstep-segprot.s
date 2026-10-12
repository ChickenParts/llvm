# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj \
# RUN:     %t/nextstep.s -o %t/nextstep.o
# RUN: ld64.lld -arch m68k -static -seglinkedit \
# RUN:     -segprot __LINKEDIT rwx r -segprot __DATA rwx rw \
# RUN:     -e _main %t/nextstep.o -o %t/nextstep
# RUN: llvm-readobj --macho-segment %t/nextstep \
# RUN:     | FileCheck %s --check-prefix=NEXTSTEP
# RUN: not ld64.lld -arch m68k -static -seglinkedit \
# RUN:     -segprot __LINKEDIT rx w -e _main %t/nextstep.o \
# RUN:     -o %t/invalid-protection 2>&1 \
# RUN:     | FileCheck %s --check-prefix=SUBSET
# RUN: llvm-mc -triple=x86_64-apple-macosx10.15 -filetype=obj \
# RUN:     %t/modern.s -o %t/modern.o
# RUN: not ld64.lld -arch x86_64 -platform_version macos 14.0.0 14.0.0 \
# RUN:     -dylib -segprot __LINKEDIT rwx r %t/modern.o \
# RUN:     -o %t/modern 2>&1 | FileCheck %s --check-prefix=MODERN

# NEXTSTEP:        Name: __DATA
# NEXTSTEP-NEXT:   Size:
# NEXTSTEP-NEXT:   vmaddr:
# NEXTSTEP-NEXT:   vmsize:
# NEXTSTEP-NEXT:   fileoff:
# NEXTSTEP-NEXT:   filesize:
# NEXTSTEP-NEXT:   maxprot: rwx
# NEXTSTEP-NEXT:   initprot: rw-
# NEXTSTEP:        Name: __LINKEDIT
# NEXTSTEP-NEXT:   Size:
# NEXTSTEP-NEXT:   vmaddr:
# NEXTSTEP-NEXT:   vmsize:
# NEXTSTEP-NEXT:   fileoff:
# NEXTSTEP-NEXT:   filesize:
# NEXTSTEP-NEXT:   maxprot: rwx
# NEXTSTEP-NEXT:   initprot: r--

# SUBSET: error: invalid argument '-segprot __LINKEDIT rx w': init must not be more permissive than max
# MODERN: error: -segprot cannot be used to change __LINKEDIT's protections

#--- nextstep.s
.section __TEXT,__text
.globl _main
_main:
  moveq #0, %d0
  rts
.section __DATA,__data
  .long 0x12345678

#--- modern.s
.section __TEXT,__text
.globl _main
_main:
  retq
