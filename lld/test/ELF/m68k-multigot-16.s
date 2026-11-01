# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k -filetype=obj %t/a.s -o %t/a.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/b.s -o %t/b.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/boundary.s -o %t/boundary.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/overflow.s -o %t/overflow.o
# RUN: ld.lld --got=multigot -shared %t/a.o %t/b.o -o %t/tables.so
# RUN: ld.lld --got=multigot -shared %t/boundary.o -o %t/fit.so
# RUN: not ld.lld --got=multigot -shared %t/overflow.o -o %t/overflow.so 2>&1 | FileCheck %s
# CHECK: M68k multigot input object exceeds narrow GOT range

## Each object fits in a signed 16-bit table but their union does not.
#--- a.s
.text
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.altmacro
.macro item n
.word a\n@GOTOFF
.endm
.set n,0
.rept 8193
item %n
.set n,n+1
.endr
#--- b.s
.text
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.altmacro
.macro item n
.word b\n@GOTOFF
.endm
.set n,0
.rept 8193
item %n
.set n,n+1
.endr
#--- boundary.s
.text
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.altmacro
.macro item n
.word c\n@GOTOFF
.endm
.set n,0
.rept 16384
item %n
.set n,n+1
.endr
#--- overflow.s
.text
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.altmacro
.macro item n
.word d\n@GOTOFF
.endm
.set n,0
.rept 16385
item %n
.set n,n+1
.endr
