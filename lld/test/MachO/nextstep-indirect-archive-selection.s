# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-archive.s -o %t/main-archive.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/first-alias.s -o %t/first-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/later-target.s -o %t/later-target.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/later-duplicate-alias.s -o %t/later-duplicate-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-fixed-vm.s -o %t/main-fixed-vm.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/fixed-vm-first-alias.s -o %t/fixed-vm-first-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/fixed-vm-later-alias.s -o %t/fixed-vm-later-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/fixed-vm-import.s -o %t/fixed-vm-import.o
# RUN: not ld64.lld -arch m68k -static -e _start %t/main-fixed-vm.o %t/fixed-vm-first-alias.o %t/fixed-vm-later-alias.o %t/fixed-vm-import.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=FIXED-VM-DUP
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/fixed-vm-local-alias.s -o %t/fixed-vm-local-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/fixed-vm-local-target.s -o %t/fixed-vm-local-target.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/fixed-vm-physical-alias-import.s -o %t/fixed-vm-physical-alias-import.o
# RUN: ld64.lld -arch m68k -static -e _start %t/main-fixed-vm.o %t/fixed-vm-local-alias.o %t/fixed-vm-local-target.o %t/fixed-vm-physical-alias-import.o -o %t/fixed-vm-local-alias.out
# RUN: llvm-nm -n %t/fixed-vm-local-alias.out | FileCheck %s --check-prefix=FIXED-VM-LOCAL-SYMS
# RUN: llvm-ar rcs %t/libfirst.a %t/first-alias.o
# RUN: llvm-ar rcs %t/liblater.a %t/later-target.o %t/later-duplicate-alias.o
# RUN: llvm-ar rcs %t/libfixed-first.a %t/fixed-vm-first-alias.o
# RUN: llvm-ar rcs %t/libfixed-later.a %t/fixed-vm-later-alias.o %t/fixed-vm-import.o
# RUN: ld64.lld -arch m68k -static -e _start %t/main-archive.o %t/libfirst.a %t/liblater.a -o %t/archive.out -why_load | FileCheck %s --check-prefix=ARCHIVE-LOAD
# RUN: llvm-nm -n %t/archive.out | FileCheck %s --check-prefix=ARCHIVE-SYMS
# RUN: ld64.lld -arch m68k -static -e _start %t/main-fixed-vm.o %t/libfixed-first.a %t/libfixed-later.a -o %t/fixed-vm.out -why_load | FileCheck %s --check-prefix=FIXED-VM-LOAD
# RUN: llvm-nm -n %t/fixed-vm.out | FileCheck %s --check-prefix=FIXED-VM-SYMS

# A direct alias may be seen before its fixed-VM referent. Keep a later local
# archive provider available until the referent establishes fixed-VM priority.
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge1-main.s -o %t/edge1-main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge1-late-ref.s -o %t/edge1-late-ref.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge1-direct-alias.s -o %t/edge1-direct-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge1-local.s -o %t/edge1-local.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge1-host-import.s -o %t/edge1-host-import.o
# RUN: llvm-ar rcs %t/libedge1-local.a %t/edge1-local.o
# RUN: llvm-ar rcs %t/libedge1-host-import.a %t/edge1-host-import.o
# RUN: ld64.lld -arch m68k -static -e _start %t/edge1-main.o %t/edge1-direct-alias.o %t/libedge1-local.a %t/edge1-late-ref.o %t/libedge1-host-import.a -o %t/edge1.out -why_load | FileCheck %s --check-prefix=EDGE1-LOAD
# RUN: llvm-nm -n %t/edge1.out | FileCheck %s --check-prefix=EDGE1-SYMS

# A direct alias claims a name that was already present as an unextracted lazy
# archive alias. The direct archive function remains available to override the
# fixed-VM alias after the referent is known.
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge2-main.s -o %t/edge2-main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge2-late-ref.s -o %t/edge2-late-ref.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge2-host-alias.s -o %t/edge2-host-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge2-direct-alias.s -o %t/edge2-direct-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge2-local.s -o %t/edge2-local.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge2-host-import.s -o %t/edge2-host-import.o
# RUN: llvm-ar rcs %t/libedge2-host-alias.a %t/edge2-host-alias.o
# RUN: llvm-ar rcs %t/libedge2-local.a %t/edge2-local.o
# RUN: llvm-ar rcs %t/libedge2-host-import.a %t/edge2-host-import.o
# RUN: ld64.lld -arch m68k -static -e _start %t/edge2-main.o %t/libedge2-host-alias.a %t/edge2-direct-alias.o %t/libedge2-host-import.a %t/libedge2-local.a %t/edge2-late-ref.o -o %t/edge2.out -why_load | FileCheck %s --check-prefix=EDGE2-LOAD
# RUN: llvm-nm -n %t/edge2.out | FileCheck %s --check-prefix=EDGE2-SYMS
# RUN: llvm-objdump --macho --disassemble --no-show-raw-insn %t/edge2.out | FileCheck %s --check-prefix=EDGE2-DISASM

# A provider fetched for one alias can contain another alias to a definition
# from that same member. Resolve providers before copying alias values.
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge3-main.s -o %t/edge3-main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge3-late-ref.s -o %t/edge3-late-ref.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge3-direct-alias.s -o %t/edge3-direct-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge3-local.s -o %t/edge3-local.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge3-host-import.s -o %t/edge3-host-import.o
# RUN: llvm-ar rcs %t/libedge3-local.a %t/edge3-local.o
# RUN: llvm-ar rcs %t/libedge3-host-import.a %t/edge3-host-import.o
# RUN: ld64.lld -arch m68k -static -e _start %t/edge3-main.o %t/edge3-direct-alias.o %t/libedge3-local.a %t/libedge3-host-import.a %t/edge3-late-ref.o -o %t/edge3.out -why_load | FileCheck %s --check-prefix=EDGE3-LOAD
# RUN: llvm-nm -n %t/edge3.out | FileCheck %s --check-prefix=EDGE3-SYMS

# A direct body definition arriving after a lazy candidate owns the name and
# must leave that archive member unselected.
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge4-main.s -o %t/edge4-main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge4-late-ref.s -o %t/edge4-late-ref.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge4-direct-alias.s -o %t/edge4-direct-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge4-body.s -o %t/edge4-body.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge4-local.s -o %t/edge4-local.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge4-host-import.s -o %t/edge4-host-import.o
# RUN: llvm-ar rcs %t/libedge4-local.a %t/edge4-local.o
# RUN: llvm-ar rcs %t/libedge4-host-import.a %t/edge4-host-import.o
# RUN: ld64.lld -arch m68k -static -e _start %t/edge4-main.o %t/edge4-direct-alias.o %t/libedge4-local.a %t/edge4-body.o %t/libedge4-host-import.a %t/edge4-late-ref.o -o %t/edge4.out -why_load | FileCheck %s --check-prefix=EDGE4-LOAD
# RUN: llvm-nm -n %t/edge4.out | FileCheck %s --check-prefix=EDGE4-SYMS

# A reference can extract an N_INDR member from an archive registered earlier.
# Preserve that reference while the member replaces the lazy archive symbol.
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge5-alias.s -o %t/edge5-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge5-main.s -o %t/edge5-main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge5-local.s -o %t/edge5-local.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge5-host-import.s -o %t/edge5-host-import.o
# RUN: llvm-ar rcs %t/libedge5-alias.a %t/edge5-alias.o
# RUN: llvm-ar rcs %t/libedge5-local.a %t/edge5-local.o
# RUN: llvm-ar rcs %t/libedge5-host-import.a %t/edge5-host-import.o
# RUN: ld64.lld -arch m68k -static -e _start %t/libedge5-alias.a %t/edge5-main.o %t/libedge5-local.a %t/libedge5-host-import.a -o %t/edge5.out -why_load | FileCheck %s --check-prefix=EDGE5-LOAD
# RUN: llvm-nm -n %t/edge5.out | FileCheck %s --check-prefix=EDGE5-SYMS

# The start-lib lazy-object path must preserve a reference made after its
# N_INDR entry has been registered.
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge6-alias.s -o %t/edge6-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge6-main.s -o %t/edge6-main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge6-local.s -o %t/edge6-local.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/edge6-host-import.s -o %t/edge6-host-import.o
# RUN: llvm-ar rcs %t/libedge6-local.a %t/edge6-local.o
# RUN: llvm-ar rcs %t/libedge6-host-import.a %t/edge6-host-import.o
# RUN: ld64.lld -arch m68k -static -e _start --start-lib %t/edge6-alias.o --end-lib %t/edge6-main.o %t/libedge6-local.a %t/libedge6-host-import.a -o %t/edge6.out -why_load | FileCheck %s --check-prefix=EDGE6-LOAD
# RUN: llvm-nm -n %t/edge6.out | FileCheck %s --check-prefix=EDGE6-SYMS

# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-lazy-guard.s -o %t/main-lazy-guard.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/private-alias.s -o %t/private-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/private-target.s -o %t/private-target.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/lazy-duplicate-alias.s -o %t/lazy-duplicate-alias.o
# RUN: llvm-ar rcs %t/liblazy-duplicate.a %t/lazy-duplicate-alias.o
# RUN: ld64.lld -arch m68k -static -e _start %t/liblazy-duplicate.a %t/private-alias.o %t/private-target.o %t/main-lazy-guard.o -o %t/lazy-guard.out
# RUN: llvm-nm -n %t/lazy-guard.out | FileCheck %s --check-prefix=LAZY-GUARD-SYMS
# RUN: ld64.lld -arch m68k -static -e _start %t/private-alias.o %t/liblazy-duplicate.a %t/private-target.o %t/main-lazy-guard.o -o %t/alias-before-archive.out
# RUN: llvm-nm -n %t/alias-before-archive.out | FileCheck %s --check-prefix=LAZY-GUARD-SYMS
# RUN: ld64.lld -arch m68k -static -e _start %t/private-alias.o --start-lib %t/lazy-duplicate-alias.o --end-lib %t/private-target.o %t/main-lazy-guard.o -o %t/alias-before-startlib.out
# RUN: llvm-nm -n %t/alias-before-startlib.out | FileCheck %s --check-prefix=LAZY-GUARD-SYMS

# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-startlib.s -o %t/main-startlib.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/startlib-alias.s -o %t/startlib-alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/startlib-target.s -o %t/startlib-target.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/startlib-duplicate-alias.s -o %t/startlib-duplicate-alias.o
# RUN: ld64.lld -arch m68k -static -e _start %t/main-startlib.o --start-lib %t/startlib-alias.o %t/startlib-target.o %t/startlib-duplicate-alias.o --end-lib -o %t/startlib.out -why_load | FileCheck %s --check-prefix=STARTLIB-LOAD
# RUN: llvm-nm -n %t/startlib.out | FileCheck %s --check-prefix=STARTLIB-SYMS

# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-direct.s -o %t/main-direct.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/direct-first.s -o %t/direct-first.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/direct-second.s -o %t/direct-second.o
# RUN: not ld64.lld -arch m68k -static -e _start %t/main-direct.o %t/direct-first.o %t/direct-second.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DIRECT-DUP
# RUN: llvm-ar rcs %t/libdirect-first.a %t/direct-first.o
# RUN: llvm-ar rcs %t/libdirect-second.a %t/direct-second.o
# RUN: not ld64.lld -arch m68k -static -e _start %t/main-direct.o -force_load %t/libdirect-first.a -force_load %t/libdirect-second.a -o /dev/null 2>&1 | FileCheck %s --check-prefix=FORCED-DUP

# A public N_INDR alias is deferred until all object aliases are resolved.
# Once the first archive member defines that public name, a later duplicate
# member must stay lazy. The first alias's target is still undefined at that
# point, so its definition in the later archive must be extracted.
# ARCHIVE-LOAD: _archive_alias forced load of {{.*}}libfirst.a(first-alias.o)
# ARCHIVE-LOAD: _archive_target forced load of {{.*}}liblater.a(later-target.o)
# ARCHIVE-LOAD-NOT: later-duplicate-alias.o
# ARCHIVE-SYMS-DAG: [[#%x, ARCHIVE_TARGET:]] T _archive_target
# ARCHIVE-SYMS-DAG: [[#ARCHIVE_TARGET]] T _archive_alias
# ARCHIVE-SYMS-NOT: _archive_fallback

# A duplicate N_INDR remains lazy even when its referent is a validated
# fixed-VM import. The import member still resolves the first alias's target.
# FIXED-VM-LOAD: _fixed_alias forced load of {{.*}}libfixed-first.a(fixed-vm-first-alias.o)
# FIXED-VM-LOAD-NOT: fixed-vm-later-alias.o
# FIXED-VM-LOAD: _fixed_referent forced load of {{.*}}libfixed-later.a(fixed-vm-import.o)
# FIXED-VM-LOAD-NOT: fixed-vm-later-alias.o
# FIXED-VM-SYMS-DAG: [[#%x, FIXED_VM_TARGET:]] A _fixed_referent
# FIXED-VM-SYMS-DAG: [[#FIXED_VM_TARGET]] A _fixed_alias
# FIXED-VM-DUP: error: duplicate symbol: _fixed_alias
# FIXED-VM-DUP: >>> defined in {{.*}}fixed-vm-first-alias.o
# FIXED-VM-DUP: >>> defined in {{.*}}fixed-vm-later-alias.o
# FIXED-VM-LOCAL-SYMS-DAG: [[#%x, LOCAL_TARGET:]] T _fixed_local_target
# FIXED-VM-LOCAL-SYMS-DAG: [[#LOCAL_TARGET]] T _fixed_alias

# EDGE1-LOAD-DAG: _edge1_alias forced load of {{.*}}libedge1-local.a(edge1-local.o)
# EDGE1-LOAD-DAG: _edge1_import forced load of {{.*}}libedge1-host-import.a(edge1-host-import.o)
# EDGE1-SYMS: {{[0-9a-f]+}} T _edge1_alias
# EDGE1-SYMS: 05003000 A _edge1_import

# EDGE2-LOAD: _edge2_import forced load of {{.*}}libedge2-host-import.a(edge2-host-import.o)
# EDGE2-LOAD: _edge2_alias forced load of {{.*}}libedge2-local.a(edge2-local.o)
# EDGE2-LOAD-NOT: libedge2-host-alias.a(edge2-host-alias.o)
# EDGE2-SYMS: {{[0-9a-f]+}} T _edge2_alias
# EDGE2-SYMS: 05003100 A _edge2_import
# EDGE2-DISASM-NOT: move.l #0, %d0
# EDGE2-DISASM: move.l #{{[0-9]+}}, %d0

# EDGE3-LOAD: _edge3_import forced load of {{.*}}libedge3-host-import.a(edge3-host-import.o)
# EDGE3-LOAD: _edge3_alias forced load of {{.*}}libedge3-local.a(edge3-local.o)
# EDGE3-SYMS-DAG: [[#%x, EDGE3_TARGET:]] T _edge3_target
# EDGE3-SYMS-DAG: [[#EDGE3_TARGET]] T _edge3_target_alias
# EDGE3-SYMS-DAG: {{[0-9a-f]+}} T _edge3_alias
# EDGE3-SYMS-DAG: 05003200 A _edge3_import

# EDGE4-LOAD: _edge4_import forced load of {{.*}}libedge4-host-import.a(edge4-host-import.o)
# EDGE4-LOAD-NOT: libedge4-local.a(edge4-local.o)
# EDGE4-SYMS: {{[0-9a-f]+}} T _edge4_alias

# EDGE5-LOAD-DAG: _edge5_alias forced load of {{.*}}libedge5-alias.a(edge5-alias.o)
# EDGE5-LOAD-DAG: _edge5_import forced load of {{.*}}libedge5-host-import.a(edge5-host-import.o)
# EDGE5-LOAD-DAG: _edge5_alias forced load of {{.*}}libedge5-local.a(edge5-local.o)
# EDGE5-SYMS: {{[0-9a-f]+}} T _edge5_alias
# EDGE5-SYMS: 05003500 A _edge5_import

# EDGE6-LOAD-DAG: _edge6_alias forced load of {{.*}}edge6-alias.o
# EDGE6-LOAD-DAG: _edge6_import forced load of {{.*}}libedge6-host-import.a(edge6-host-import.o)
# EDGE6-LOAD-DAG: _edge6_alias forced load of {{.*}}libedge6-local.a(edge6-local.o)
# EDGE6-SYMS: {{[0-9a-f]+}} T _edge6_alias
# EDGE6-SYMS: 05003600 A _edge6_import

# The --start-lib lazy-object path follows the same selection rule.
# STARTLIB-LOAD: _startlib_alias forced load of {{.*}}startlib-alias.o
# STARTLIB-LOAD: _startlib_target forced load of {{.*}}startlib-target.o
# STARTLIB-LOAD-NOT: startlib-duplicate-alias.o
# STARTLIB-SYMS-DAG: [[#%x, STARTLIB_TARGET:]] T _startlib_target
# STARTLIB-SYMS-DAG: [[#STARTLIB_TARGET]] T _startlib_alias
# STARTLIB-SYMS-NOT: _startlib_fallback

# A private-extern N_INDR name also claims the public name before it is
# materialized. A pre-registered archive member must not be fetched when a
# later undefined reference sees that alias. Conversely, if the alias comes
# first, later archive and start-lib lazy registration must keep its duplicate
# member lazy; the successful links exercise the null symbol-table lookup from
# that path.
# LAZY-GUARD-SYMS-DAG: [[#%x, PRIVATE_TARGET:]] {{[Tt]}} _private_target
# LAZY-GUARD-SYMS-DAG: [[#PRIVATE_TARGET]] {{[Tt]}} _private_alias
# LAZY-GUARD-SYMS-NOT: _lazy_fallback

# Explicitly loaded conflicting aliases remain duplicate definitions.
# DIRECT-DUP: error: duplicate symbol: _direct_alias
# DIRECT-DUP: >>> defined in {{.*}}direct-first.o
# DIRECT-DUP: >>> defined in {{.*}}direct-second.o
# FORCED-DUP: error: duplicate symbol: _direct_alias
# FORCED-DUP: >>> defined in {{.*}}libdirect-first.a(direct-first.o)
# FORCED-DUP: >>> defined in {{.*}}libdirect-second.a(direct-second.o)

#--- main-archive.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_archive_alias, %d0
  rts

#--- first-alias.s
.globl _archive_alias
.set _archive_alias, _archive_target

#--- later-target.s
.section __TEXT,__text
.globl _archive_target
_archive_target:
  moveq #11, %d0
  rts

#--- later-duplicate-alias.s
.globl _archive_alias
.set _archive_alias, _archive_fallback
.section __TEXT,__text
.globl _archive_fallback
_archive_fallback:
  moveq #22, %d0
  rts

#--- main-fixed-vm.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_fixed_alias, %d0
  rts

#--- fixed-vm-first-alias.s
.globl _fixed_alias
.set _fixed_alias, _fixed_referent

#--- fixed-vm-later-alias.s
.globl _fixed_alias
.set _fixed_alias, _fixed_referent

#--- fixed-vm-import.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _fixed_referent
_fixed_referent = 0x0500285a
.globl .file_definition_libsys_s.B.shlib_fixedimport.o
.set .file_definition_libsys_s.B.shlib_fixedimport.o, 0
.globl .shared_library_information_libsys_s.B.shlib

#--- fixed-vm-local-alias.s
.globl _fixed_alias
_fixed_alias = _fixed_local_target

#--- fixed-vm-local-target.s
.section __TEXT,__text
.globl _fixed_local_target
_fixed_local_target:
  moveq #10, %d0
  rts

#--- fixed-vm-physical-alias-import.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _fixed_alias
_fixed_alias = 0x05003400
.globl .file_definition_libsys_s.B.shlib_fixedaliasimport.o
.set .file_definition_libsys_s.B.shlib_fixedaliasimport.o, 0
.globl .shared_library_information_libsys_s.B.shlib

#--- main-lazy-guard.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_private_alias, %d0
  rts

#--- private-alias.s
.private_extern _private_alias
.set _private_alias, _private_target

#--- private-target.s
.section __TEXT,__text
.globl _private_target
_private_target:
  moveq #55, %d0
  rts

#--- lazy-duplicate-alias.s
.globl _private_alias
.set _private_alias, _lazy_fallback
.section __TEXT,__text
.globl _lazy_fallback
_lazy_fallback:
  moveq #66, %d0
  rts

#--- main-startlib.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_startlib_alias, %d0
  rts

#--- startlib-alias.s
.globl _startlib_alias
.set _startlib_alias, _startlib_target

#--- startlib-target.s
.section __TEXT,__text
.globl _startlib_target
_startlib_target:
  moveq #33, %d0
  rts

#--- startlib-duplicate-alias.s
.globl _startlib_alias
.set _startlib_alias, _startlib_fallback
.section __TEXT,__text
.globl _startlib_fallback
_startlib_fallback:
  moveq #44, %d0
  rts

#--- main-direct.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_direct_alias, %d0
  rts

#--- direct-first.s
.globl _direct_alias
.set _direct_alias, _direct_first_target
.section __TEXT,__text
.globl _direct_first_target
_direct_first_target:
  rts

#--- direct-second.s
.globl _direct_alias
.set _direct_alias, _direct_second_target
.section __TEXT,__text
.globl _direct_second_target
_direct_second_target:
  rts

#--- edge1-main.s
.section __TEXT,__text
.globl _start
_start:
  jsr _edge1_late_ref
  rts

#--- edge1-late-ref.s
.section __TEXT,__text
.globl _edge1_late_ref
_edge1_late_ref:
  move.l #_edge1_alias, %d0
  rts

#--- edge1-direct-alias.s
.globl _edge1_alias
_edge1_alias = _edge1_import

#--- edge1-local.s
.section __TEXT,__text
.globl _edge1_alias
_edge1_alias:
  moveq #43, %d0
  rts

#--- edge1-host-import.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _edge1_import
_edge1_import = 0x05003000
.globl .file_definition_libsys_s.B.shlib_edge1.o
.set .file_definition_libsys_s.B.shlib_edge1.o, 0
.globl .shared_library_information_libsys_s.B.shlib

#--- edge2-main.s
.section __TEXT,__text
.globl _start
_start:
  jsr _edge2_late_ref
  rts

#--- edge2-late-ref.s
.section __TEXT,__text
.globl _edge2_late_ref
_edge2_late_ref:
  move.l #_edge2_alias, %d0
  rts

#--- edge2-host-alias.s
.globl _edge2_alias
_edge2_alias = _edge2_import

#--- edge2-direct-alias.s
.globl _edge2_alias
_edge2_alias = _edge2_import

#--- edge2-local.s
.section __TEXT,__text
.globl _edge2_alias
_edge2_alias:
  moveq #44, %d0
  rts

#--- edge2-host-import.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _edge2_import
_edge2_import = 0x05003100
.globl .file_definition_libsys_s.B.shlib_edge2.o
.set .file_definition_libsys_s.B.shlib_edge2.o, 0
.globl .shared_library_information_libsys_s.B.shlib

#--- edge3-main.s
.section __TEXT,__text
.globl _start
_start:
  jsr _edge3_late_ref
  rts

#--- edge3-late-ref.s
.section __TEXT,__text
.globl _edge3_late_ref
_edge3_late_ref:
  move.l #_edge3_alias, %d0
  rts

#--- edge3-direct-alias.s
.globl _edge3_alias
_edge3_alias = _edge3_import

#--- edge3-local.s
.section __TEXT,__text
.globl _edge3_alias
_edge3_alias:
  moveq #77, %d0
  rts
.globl _edge3_target
_edge3_target:
  moveq #88, %d0
  rts
.globl _edge3_target_alias
_edge3_target_alias = _edge3_target

#--- edge3-host-import.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _edge3_import
_edge3_import = 0x05003200
.globl .file_definition_libsys_s.B.shlib_edge3.o
.set .file_definition_libsys_s.B.shlib_edge3.o, 0
.globl .shared_library_information_libsys_s.B.shlib

#--- edge4-main.s
.section __TEXT,__text
.globl _start
_start:
  jsr _edge4_late_ref
  rts

#--- edge4-late-ref.s
.section __TEXT,__text
.globl _edge4_late_ref
_edge4_late_ref:
  move.l #_edge4_alias, %d0
  rts

#--- edge4-direct-alias.s
.globl _edge4_alias
_edge4_alias = _edge4_import

#--- edge4-body.s
.section __TEXT,__text
.globl _edge4_alias
_edge4_alias:
  moveq #99, %d0
  rts

#--- edge4-local.s
.section __TEXT,__text
.globl _edge4_alias
_edge4_alias:
  moveq #100, %d0
  rts

#--- edge4-host-import.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _edge4_import
_edge4_import = 0x05003300
.globl .file_definition_libsys_s.B.shlib_edge4.o
.set .file_definition_libsys_s.B.shlib_edge4.o, 0
.globl .shared_library_information_libsys_s.B.shlib

#--- edge5-alias.s
.globl _edge5_alias
_edge5_alias = _edge5_import

#--- edge5-main.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_edge5_alias, %d0
  rts

#--- edge5-local.s
.section __TEXT,__text
.globl _edge5_alias
_edge5_alias:
  moveq #51, %d0
  rts

#--- edge5-host-import.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _edge5_import
_edge5_import = 0x05003500
.globl .file_definition_libsys_s.B.shlib_edge5.o
.set .file_definition_libsys_s.B.shlib_edge5.o, 0
.globl .shared_library_information_libsys_s.B.shlib

#--- edge6-alias.s
.globl _edge6_alias
_edge6_alias = _edge6_import

#--- edge6-main.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_edge6_alias, %d0
  rts

#--- edge6-local.s
.section __TEXT,__text
.globl _edge6_alias
_edge6_alias:
  moveq #61, %d0
  rts

#--- edge6-host-import.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _edge6_import
_edge6_import = 0x05003600
.globl .file_definition_libsys_s.B.shlib_edge6.o
.set .file_definition_libsys_s.B.shlib_edge6.o, 0
.globl .shared_library_information_libsys_s.B.shlib
