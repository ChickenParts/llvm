# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main.s -o %t/main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-empty.s -o %t/main-empty.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-alias.s -o %t/main-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/late-aux-use.s -o %t/late-aux-use.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/host-import.s -o %t/hostimport.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/setjmp-main.s -o %t/setjmp-main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/setjmp-local.s -o %t/setjmp-local.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/setjmp-host-import.s -o %t/setjmp-host-import.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/setjmp-host-wrong-marker.s -o %t/setjmp-host-wrong-marker.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/setjmp-wrong-marker-duplicate.s -o %t/setjmp-wrong-marker-duplicate.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/setjmp-host-nonzero-marker.s -o %t/setjmp-host-nonzero-marker.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/setjmp-nonzero-marker-duplicate.s -o %t/setjmp-nonzero-marker-duplicate.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/setjmp-section-marker.s -o %t/setjmp-section-marker.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/setjmp-local-marker-duplicate.s -o %t/setjmp-local-marker-duplicate.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/local.s -o %t/local.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/local-aux.s -o %t/local-aux.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/host-alias.s -o %t/host-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/local-alias.s -o %t/local-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/common.s -o %t/common.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/common-alias.s -o %t/common-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/ordinary-absolute.s -o %t/ordinary-absolute.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/duplicate-absolute.s -o %t/duplicate-absolute.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/host-import-partial.s -o %t/hostimportpartial.o
# RUN: llvm-ar rcs %t/libhost-imports.a %t/hostimport.o
# RUN: llvm-ar rcs %t/libsetjmp-host-imports.a %t/setjmp-host-import.o
# RUN: llvm-ar rcs %t/libhost-alias.a %t/host-alias.o %t/hostimport.o
# RUN: llvm-ar rcs %t/liblocal.a %t/local.o
# RUN: llvm-ar rcs %t/liblocal-aux.a %t/local-aux.o
# RUN: llvm-ar rcs %t/liblocal-alias.a %t/local-alias.o
# RUN: ld64.lld -arch m68k -static -e _start -o %t/object-host-first %t/main.o %t/hostimport.o %t/local.o
# RUN: llvm-nm %t/object-host-first | FileCheck %s --check-prefix=LOCAL
# RUN: ld64.lld -arch m68k -static -e _start -o %t/setjmp-local-replacement %t/setjmp-main.o %t/setjmp-local.o %t/libsetjmp-host-imports.a -why_load | FileCheck %s --check-prefix=SETJMP-ARCHIVE-LOAD
# RUN: llvm-nm %t/setjmp-local-replacement | FileCheck %s --check-prefix=SETJMP-LOCAL-NM
# RUN: ld64.lld -arch m68k -static -e _start -u .file_definition_libsys_s.B.shlib_setjmp.o -o %t/setjmp-marker-forces-host %t/main-empty.o %t/libsetjmp-host-imports.a -why_load | FileCheck %s --check-prefix=SETJMP-MARKER-LOAD
# RUN: ld64.lld -arch m68k -static -e _start -u .file_definition_libsys_s.B.shlib_setjmp.o -o %t/setjmp-local-marker-satisfies %t/main-empty.o %t/setjmp-local.o %t/libsetjmp-host-imports.a
# RUN: llvm-nm %t/setjmp-local-marker-satisfies | FileCheck %s --check-prefix=SETJMP-LOCAL-MARKER-NM --implicit-check-not=" A _longjmp" --implicit-check-not=" A _setjmp"
# RUN: ld64.lld -arch m68k -static -e _start -o %t/setjmp-host-first %t/setjmp-main.o %t/setjmp-host-import.o %t/setjmp-local.o
# RUN: llvm-nm %t/setjmp-host-first | FileCheck %s --check-prefix=SETJMP-LOCAL-NM
# RUN: ld64.lld -arch m68k -static -e _start -o %t/object-local-first %t/main.o %t/local.o %t/hostimport.o
# RUN: llvm-nm %t/object-local-first | FileCheck %s --check-prefix=LOCAL
# RUN: ld64.lld -arch m68k -static -e _start -o %t/archive-host-first %t/main.o %t/libhost-imports.a %t/liblocal.a -why_load | FileCheck %s --check-prefix=LOCAL-ARCHIVE-LOAD
# RUN: llvm-nm %t/archive-host-first | FileCheck %s --check-prefix=LOCAL
# RUN: llvm-objdump --macho --section-headers %t/archive-host-first | FileCheck %s --check-prefix=INIT-SECTION
# RUN: ld64.lld -arch m68k -static -e _start -o %t/archive-local-first %t/main.o %t/liblocal.a %t/libhost-imports.a -why_load | FileCheck %s --check-prefix=LOCAL-ARCHIVE-LOAD
# RUN: llvm-nm %t/archive-local-first | FileCheck %s --check-prefix=LOCAL
# RUN: ld64.lld -arch m68k -static -e _start -o %t/archive-alias-host-first %t/main-alias.o %t/libhost-alias.a %t/liblocal-alias.a -why_load | FileCheck %s --check-prefix=ALIAS-ARCHIVE-LOAD
# RUN: llvm-nm %t/archive-alias-host-first | FileCheck %s --check-prefix=LOCAL-ALIAS
# RUN: ld64.lld -arch m68k -static -e _start -o %t/archive-distinct-lazy %t/main.o %t/liblocal-aux.a %t/libhost-imports.a %t/late-aux-use.o -why_load | FileCheck %s --check-prefix=DISTINCT-LAZY-LOAD
# RUN: llvm-nm %t/archive-distinct-lazy | FileCheck %s --check-prefix=DISTINCT-LAZY
# RUN: ld64.lld -arch m68k -static -e _start -o %t/lazy-import-late-reference %t/main-empty.o %t/libhost-imports.a %t/late-aux-use.o %t/liblocal-aux.a -why_load | FileCheck %s --check-prefix=LATE-REFERENCE-LOAD
# RUN: llvm-nm %t/lazy-import-late-reference | FileCheck %s --check-prefix=LATE-REFERENCE-LOCAL
# RUN: ld64.lld -arch m68k -static -e _start -o %t/start-lib-late-reference %t/main-empty.o --start-lib %t/hostimport.o --end-lib %t/late-aux-use.o %t/liblocal-aux.a -why_load | FileCheck %s --check-prefix=LATE-REFERENCE-LOAD
# RUN: llvm-nm %t/start-lib-late-reference | FileCheck %s --check-prefix=LATE-REFERENCE-LOCAL
# RUN: ld64.lld -arch m68k -static -e _start -o %t/archive-self-lazy-alias %t/main.o %t/libhost-imports.a %t/host-alias.o
# RUN: llvm-nm %t/archive-self-lazy-alias | FileCheck %s --check-prefix=SELF-LAZY-ALIAS
# RUN: ld64.lld -arch m68k -static -e _start -o %t/start-lib-self-lazy-alias %t/main.o --start-lib %t/hostimport.o --end-lib %t/host-alias.o
# RUN: llvm-nm %t/start-lib-self-lazy-alias | FileCheck %s --check-prefix=SELF-LAZY-ALIAS
# RUN: ld64.lld -arch m68k -static -e _start -o %t/common-alias %t/main-alias.o %t/host-alias.o %t/hostimport.o %t/common-alias.o
# RUN: llvm-nm %t/common-alias | FileCheck %s --check-prefix=COMMON-ALIAS
# RUN: ld64.lld -arch m68k -static -e _start -o %t/common-host-first %t/main.o %t/hostimport.o %t/common.o
# RUN: llvm-nm %t/common-host-first | FileCheck %s --check-prefix=IMPORT
# RUN: ld64.lld -arch m68k -static -e _start -o %t/common-local-first %t/main.o %t/common.o %t/hostimport.o
# RUN: llvm-nm %t/common-local-first | FileCheck %s --check-prefix=IMPORT
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/ordinary-absolute-duplicate %t/ordinary-absolute.o %t/duplicate-absolute.o 2>&1 | FileCheck %s --check-prefix=DUPLICATE-ABSOLUTE
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/partial-marker-absolute-duplicate %t/hostimportpartial.o %t/duplicate-absolute.o 2>&1 | FileCheck %s --check-prefix=PARTIAL-MARKER-DUPLICATE
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/wrong-marker-duplicate %t/main-empty.o %t/setjmp-host-wrong-marker.o %t/setjmp-wrong-marker-duplicate.o 2>&1 | FileCheck %s --check-prefix=WRONG-MARKER-DUPLICATE
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/nonzero-marker-duplicate %t/main-empty.o %t/setjmp-host-nonzero-marker.o %t/setjmp-nonzero-marker-duplicate.o 2>&1 | FileCheck %s --check-prefix=NONZERO-MARKER-DUPLICATE
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/valid-nonzero-marker-host-first %t/main-empty.o %t/setjmp-host-import.o %t/setjmp-nonzero-marker-duplicate.o 2>&1 | FileCheck %s --check-prefix=VALID-NONZERO-MARKER-DUPLICATE
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/valid-nonzero-marker-nonzero-first %t/main-empty.o %t/setjmp-nonzero-marker-duplicate.o %t/setjmp-host-import.o 2>&1 | FileCheck %s --check-prefix=VALID-NONZERO-MARKER-DUPLICATE
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/valid-section-marker-host-first %t/main-empty.o %t/setjmp-host-import.o %t/setjmp-section-marker.o 2>&1 | FileCheck %s --check-prefix=VALID-SECTION-MARKER-DUPLICATE
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/valid-section-marker-section-first %t/main-empty.o %t/setjmp-section-marker.o %t/setjmp-host-import.o 2>&1 | FileCheck %s --check-prefix=VALID-SECTION-MARKER-DUPLICATE
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/local-marker-duplicate-host-first %t/main-empty.o %t/setjmp-host-import.o %t/setjmp-local.o %t/setjmp-local-marker-duplicate.o 2>&1 | FileCheck %s --check-prefix=LOCAL-MARKER-DUPLICATE
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/local-marker-duplicate-host-middle %t/main-empty.o %t/setjmp-local.o %t/setjmp-host-import.o %t/setjmp-local-marker-duplicate.o 2>&1 | FileCheck %s --check-prefix=LOCAL-MARKER-DUPLICATE

# LOCAL: {{[0-9a-f]+}} T _runtime_entry
# LOCAL-ARCHIVE-LOAD: _runtime_entry forced load of {{.*}}liblocal.a(local.o)
# LOCAL-ALIAS: {{[0-9a-f]+}} T _runtime_alias
# ALIAS-ARCHIVE-LOAD: _runtime_alias forced load of {{.*}}liblocal-alias.a(local-alias.o)
# DISTINCT-LAZY-LOAD: _runtime_aux forced load of {{.*}}liblocal-aux.a(local-aux.o)
# DISTINCT-LAZY: {{[0-9a-f]+}} T _runtime_aux
# LATE-REFERENCE-LOAD: _runtime_aux forced load of {{.*}}liblocal-aux.a(local-aux.o)
# LATE-REFERENCE-LOCAL: {{[0-9a-f]+}} T _runtime_aux
# IMPORT: 05002858 A _runtime_entry
# SELF-LAZY-ALIAS: 0500285a A _runtime_alias
# COMMON-ALIAS: 0500285a A _runtime_alias
# INIT-SECTION: __fvmlib_init0 00000008
# DUPLICATE-ABSOLUTE: error: duplicate symbol: _ordinary_absolute
# DUPLICATE-ABSOLUTE: >>> defined in {{.*}}ordinary-absolute.o
# DUPLICATE-ABSOLUTE: >>> defined in {{.*}}duplicate-absolute.o
# PARTIAL-MARKER-DUPLICATE: error: duplicate symbol: _ordinary_absolute
# SETJMP-ARCHIVE-LOAD: _longjmp forced load of {{.*}}libsetjmp-host-imports.a(setjmp-host-import.o)
# SETJMP-LOCAL-NM: {{[0-9a-f]+}} T __longjmp
# SETJMP-LOCAL-NM: {{[0-9a-f]+}} T __setjmp
# SETJMP-LOCAL-NM: 05002864 A _longjmp
# SETJMP-LOCAL-NM: 05002ec4 A _setjmp
# SETJMP-MARKER-LOAD: .file_definition_libsys_s.B.shlib_setjmp.o forced load of {{.*}}libsetjmp-host-imports.a(setjmp-host-import.o)
# SETJMP-LOCAL-MARKER-NM: {{[0-9a-f]+}} T __longjmp
# SETJMP-LOCAL-MARKER-NM: {{[0-9a-f]+}} T __setjmp
# WRONG-MARKER-DUPLICATE: error: duplicate symbol: .file_definition_otherlib.B.shlib_setjmp.o
# NONZERO-MARKER-DUPLICATE: error: duplicate symbol: .file_definition_libsys_s.B.shlib_setjmp.o
# VALID-NONZERO-MARKER-DUPLICATE: error: duplicate symbol: .file_definition_libsys_s.B.shlib_setjmp.o
# VALID-SECTION-MARKER-DUPLICATE: error: duplicate symbol: .file_definition_libsys_s.B.shlib_setjmp.o
# LOCAL-MARKER-DUPLICATE: error: duplicate symbol: .file_definition_libsys_s.B.shlib_setjmp.o
# LOCAL-MARKER-DUPLICATE: >>> defined in {{.*}}setjmp-local.o
# LOCAL-MARKER-DUPLICATE: >>> defined in {{.*}}setjmp-local-marker-duplicate.o

#--- main.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_runtime_entry, %d0
  rts

#--- main-empty.s
.section __TEXT,__text
.globl _start
_start:
  rts

#--- main-alias.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_runtime_alias, %d0
  rts

#--- late-aux-use.s
.section __TEXT,__text
.globl _late_aux_use
_late_aux_use:
  move.l #_runtime_aux, %d0
  rts

#--- host-import.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _runtime_aux
_runtime_aux = 0x0500285a
.globl _runtime_entry
_runtime_entry = 0x05002858
.globl .file_definition_libsys_s.B.shlib_hostimport.o
.set .file_definition_libsys_s.B.shlib_hostimport.o, 0
.globl .shared_library_information_libsys_s.B.shlib

#--- setjmp-main.s
.section __TEXT,__text
.globl _start
_start:
  jsr __setjmp
  jsr __longjmp
  jsr _setjmp
  jsr _longjmp
  rts

#--- setjmp-local.s
.section __TEXT,__text
.globl __setjmp
__setjmp:
  moveq #42, %d0
  rts
.globl __longjmp
__longjmp:
  moveq #43, %d0
  rts
.globl .file_definition_libsys_s.B.shlib__setjmp.o
.set .file_definition_libsys_s.B.shlib__setjmp.o, 0
.globl .file_definition_libsys_s.B.shlib_setjmp.o
.set .file_definition_libsys_s.B.shlib_setjmp.o, 0

#--- setjmp-host-import.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _setjmp
_setjmp = 0x05002ec4
.globl _longjmp
_longjmp = 0x05002864
.globl .file_definition_libsys_s.B.shlib_setjmp.o
.set .file_definition_libsys_s.B.shlib_setjmp.o, 0
.globl .shared_library_information_libsys_s.B.shlib

#--- setjmp-host-wrong-marker.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl .file_definition_libsys_s.B.shlib_hostimport.o
.set .file_definition_libsys_s.B.shlib_hostimport.o, 0
.globl .file_definition_otherlib.B.shlib_setjmp.o
.set .file_definition_otherlib.B.shlib_setjmp.o, 0
.globl .shared_library_information_libsys_s.B.shlib

#--- setjmp-wrong-marker-duplicate.s
.globl .file_definition_otherlib.B.shlib_setjmp.o
.set .file_definition_otherlib.B.shlib_setjmp.o, 0

#--- setjmp-host-nonzero-marker.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl .file_definition_libsys_s.B.shlib_hostimport.o
.set .file_definition_libsys_s.B.shlib_hostimport.o, 0
.globl .file_definition_libsys_s.B.shlib_setjmp.o
.set .file_definition_libsys_s.B.shlib_setjmp.o, 1
.globl .shared_library_information_libsys_s.B.shlib

#--- setjmp-nonzero-marker-duplicate.s
.globl .file_definition_libsys_s.B.shlib_setjmp.o
.set .file_definition_libsys_s.B.shlib_setjmp.o, 1

#--- setjmp-section-marker.s
.section __TEXT,__text
.globl .file_definition_libsys_s.B.shlib_setjmp.o
.file_definition_libsys_s.B.shlib_setjmp.o:
  rts

#--- setjmp-local-marker-duplicate.s
.globl .file_definition_libsys_s.B.shlib_setjmp.o
.set .file_definition_libsys_s.B.shlib_setjmp.o, 0

#--- host-alias.s
.globl _runtime_alias
_runtime_alias = _runtime_aux

#--- local.s
.section __TEXT,__text
.globl _runtime_entry
_runtime_entry:
  moveq #42, %d0
  rts

#--- local-aux.s
.section __TEXT,__text
.globl _runtime_aux
_runtime_aux:
  moveq #44, %d0
  rts

#--- local-alias.s
.section __TEXT,__text
.globl _runtime_alias
_runtime_alias:
  moveq #43, %d0
  rts

#--- common.s
.comm _runtime_entry,4

#--- common-alias.s
.comm _runtime_alias,4

#--- host-import-partial.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _ordinary_absolute
_ordinary_absolute = 0x1111
.globl .file_definition_libsys_s.B.shlib_hostimportpartial.o
.set .file_definition_libsys_s.B.shlib_hostimportpartial.o, 0
.globl .shared_library_information_other.shlib

#--- ordinary-absolute.s
.globl _ordinary_absolute
_ordinary_absolute = 0x1234

#--- duplicate-absolute.s
.globl _ordinary_absolute
_ordinary_absolute = 0x5678
