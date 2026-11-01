# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k -filetype=obj %t/a.s -o %t/a.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/b.s -o %t/b.o
# RUN: ld.lld --got=multigot -shared %t/a.o %t/b.o -o %t.so
# RUN: llvm-readobj -r %t.so | FileCheck %s
## Both objects fit in the same table: the shared table needs one slot and
## the canonical GOT retains its own slot.
# CHECK-COUNT-2: R_68K_GLOB_DAT shared
# CHECK-NOT: R_68K_GLOB_DAT shared
#--- a.s
.text
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.byte shared@GOTOFF
#--- b.s
.text
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.byte shared@GOTOFF
