# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-archive.s -o %t/main-archive.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/preferred.s -o %t/preferred.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/fallback.s -o %t/fallback.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/unused.s -o %t/unused.o
# RUN: llvm-ar rcs %t/libpreferred.a %t/preferred.o %t/unused.o
# RUN: llvm-ar rcs %t/libfallback.a %t/fallback.o
# RUN: ld64.lld -arch m68k -static -e _start -alias _archive_base _archive_alias -o %t/archive-alias %t/main-archive.o %t/libpreferred.a %t/libfallback.a -why_load | FileCheck %s --check-prefix=ARCHIVE-LOAD
# RUN: llvm-nm -n %t/archive-alias | FileCheck %s --check-prefix=ARCHIVE-SYMS
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-fixedvm.s -o %t/main-fixedvm.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/fixedvm.s -o %t/fixedvm.o
# RUN: llvm-ar rcs %t/libfixedvm.a %t/fixedvm.o
# RUN: ld64.lld -arch m68k -static -e _start -alias _fixedvm_base _fixedvm_alias -o %t/fixedvm-alias %t/main-fixedvm.o %t/libfixedvm.a -why_load | FileCheck %s --check-prefix=FIXEDVM-LOAD
# RUN: llvm-nm -n %t/fixedvm-alias | FileCheck %s --check-prefix=FIXEDVM-SYMS
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-indirect.s -o %t/main-indirect.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/indirect.s -o %t/indirect.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/actual.s -o %t/actual.o
# RUN: llvm-ar rcs %t/libindirect.a %t/indirect.o %t/actual.o
# RUN: ld64.lld -arch m68k -static -e _start -alias _indirect_base _cli_alias -o %t/indirect-alias %t/main-indirect.o %t/libindirect.a -why_load | FileCheck %s --check-prefix=INDIRECT-LOAD
# RUN: llvm-nm -n %t/indirect-alias | FileCheck %s --check-prefix=INDIRECT-SYMS

# The alias base is a normal lazy archive symbol. The first archive must be
# selected, and neither its unrelated member nor the later duplicate provider
# should be pulled in.
# ARCHIVE-LOAD: _archive_base forced load of {{.*}}libpreferred.a(preferred.o)
# ARCHIVE-LOAD-NOT: libfallback.a
# ARCHIVE-SYMS-DAG: [[#%x, ARCHIVE_BASE:]] T _archive_base
# ARCHIVE-SYMS-DAG: [[#%x, ARCHIVE_BASE]] T _archive_alias
# ARCHIVE-SYMS-NOT: _archive_unused
# ARCHIVE-SYMS-NOT: _fallback_only

# A lazy archive member may describe an absolute fixed-VM import rather than
# ordinary code. Its command-line alias must retain the imported address.
# FIXEDVM-LOAD: _fixedvm_base forced load of {{.*}}libfixedvm.a(fixedvm.o)
# FIXEDVM-SYMS-DAG: 05002858 A _fixedvm_base
# FIXEDVM-SYMS-DAG: 05002858 A _fixedvm_alias

# The archive member defines the alias base as an object-level N_INDR symbol.
# The command-line alias must be resolved after that object alias is created.
# INDIRECT-LOAD: _indirect_base forced load of {{.*}}libindirect.a(indirect.o)
# INDIRECT-SYMS-DAG: [[#%x, INDIRECT_FUNCTION:]] T _actual_function
# INDIRECT-SYMS-DAG: [[#%x, INDIRECT_FUNCTION]] T _indirect_base
# INDIRECT-SYMS-DAG: [[#%x, INDIRECT_FUNCTION]] T _cli_alias

#--- main-archive.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_archive_alias, %d0
  rts

#--- preferred.s
.section __TEXT,__text
.globl _archive_base
_archive_base:
  moveq #42, %d0
  rts

#--- fallback.s
.section __TEXT,__text
.globl _archive_base
_archive_base:
  moveq #99, %d0
  rts
.globl _fallback_only
_fallback_only:
  rts

#--- unused.s
.section __TEXT,__text
.globl _archive_unused
_archive_unused:
  rts

#--- main-fixedvm.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_fixedvm_alias, %d0
  rts

#--- fixedvm.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _fixedvm_base
_fixedvm_base = 0x05002858
.globl .file_definition_libsys_s.B.shlib_fixedvm.o
.set .file_definition_libsys_s.B.shlib_fixedvm.o, 0
.globl .shared_library_information_libsys_s.B.shlib

#--- main-indirect.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_cli_alias, %d0
  rts

#--- indirect.s
.globl _indirect_base
.set _indirect_base, _actual_function

#--- actual.s
.section __TEXT,__text
.globl _actual_function
_actual_function:
  moveq #73, %d0
  rts
