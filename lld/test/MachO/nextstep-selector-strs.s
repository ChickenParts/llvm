# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %s -o %t.o
# RUN: ld64.lld -arch m68k -static -e _main %t.o -o %t.dedup
# RUN: llvm-objdump --macho --private-headers %t.dedup | FileCheck %s --check-prefix=DEDUP
# RUN: llvm-nm --numeric-sort %t.dedup > %t.refs
# RUN: llvm-objdump --macho --section="__DATA,__data" %t.dedup >> %t.refs
# RUN: FileCheck %s --check-prefix=REF < %t.refs
# RUN: ld64.lld --no-deduplicate-strings -arch m68k -static -e _main %t.o -o %t.no-dedup
# RUN: llvm-objdump --macho --private-headers %t.no-dedup | FileCheck %s --check-prefix=NO-DEDUP

# The original NeXT runtime finds selector names in the __OBJC selector pool.
# Keep that pool in its original segment and section when linking cstring input.
# Equal ordinary cstrings remain in __TEXT, and the two pools deduplicate
# independently.
# DEDUP: sectname __cstring
# DEDUP-NEXT: segname __TEXT
# DEDUP: size 0x0000000e
# DEDUP: type S_CSTRING_LITERALS
# DEDUP: sectname __selector_strs
# DEDUP-NEXT: segname __OBJC
# DEDUP: size 0x0000000e
# DEDUP: type S_CSTRING_LITERALS
# NO-DEDUP: sectname __cstring
# NO-DEDUP-NEXT: segname __TEXT
# NO-DEDUP: size 0x0000001c
# NO-DEDUP: type S_CSTRING_LITERALS
# NO-DEDUP: sectname __selector_strs
# NO-DEDUP-NEXT: segname __OBJC
# NO-DEDUP: size 0x0000001c
# NO-DEDUP: type S_CSTRING_LITERALS
# REF-DAG: [[SELECTOR:[0-9a-f]+]] S _selector_name
# REF-DAG: [[ORDINARY:[0-9a-f]+]] S _ordinary_name
# REF: Contents of (__DATA,__data) section
# REF-NEXT: {{[0-9a-f]+}} {{0*}}[[SELECTOR]] {{0*}}[[ORDINARY]]

.section __TEXT,__text,regular,pure_instructions
.globl _main
_main:
  moveq #0, %d0
  rts

.section __OBJC,__selector_strs,cstring_literals
.globl _selector_name
_selector_name:
  .asciz "dispatchProbe"
_selector_name_duplicate:
  .asciz "dispatchProbe"

.section __TEXT,__cstring,cstring_literals
.globl _ordinary_name
_ordinary_name:
  .asciz "dispatchProbe"
_ordinary_name_duplicate:
  .asciz "dispatchProbe"

.section __DATA,__data
.long _selector_name
.long _ordinary_name
