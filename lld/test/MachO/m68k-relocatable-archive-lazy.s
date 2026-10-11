# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main.s -o %t/main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/provider.s -o %t/provider.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/unused.s -o %t/unused.o
# RUN: llvm-ar rcs %t/lib.a %t/provider.o %t/unused.o
# RUN: ld64.lld -arch m68k -r -o %t/partial.o %t/main.o %t/lib.a
# RUN: llvm-readobj --symbols %t/partial.o | FileCheck %s --check-prefix=ARCHIVE --implicit-check-not=_unused_archive_symbol
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-bad.s -o %t/main-bad.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/bad-provider.s -o %t/bad-provider.o
# RUN: llvm-ar rcs %t/lib-bad.a %t/bad-provider.o
# RUN: not ld64.lld -arch m68k -r -o %t/partial-bad.o %t/main-bad.o %t/lib-bad.a 2>&1 | FileCheck %s --check-prefix=BAD

# The archive itself and unrequested members are not concrete -r inputs.
# Extracted members are validated normally, so unsupported sections still
# produce a diagnostic when a reference selects the member that contains one.
# ARCHIVE: Name: _archive_symbol
# BAD: M68k NeXTSTEP -r does not support section __BOGUS,__bad

#--- main.s
.section __TEXT,__text,regular,pure_instructions
.globl _start
_start:
  .long _archive_symbol
  rts

#--- provider.s
.section __TEXT,__text,regular,pure_instructions
.globl _archive_symbol
_archive_symbol:
  rts

#--- unused.s
.section __BOGUS,__unused,regular
.globl _unused_archive_symbol
_unused_archive_symbol:
  .long 0

#--- main-bad.s
.section __TEXT,__text,regular,pure_instructions
.globl _start_bad
_start_bad:
  .long _bad_archive_symbol
  rts

#--- bad-provider.s
.section __BOGUS,__bad,regular
.globl _bad_archive_symbol
_bad_archive_symbol:
  .long 0
