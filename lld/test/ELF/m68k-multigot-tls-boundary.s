# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k -filetype=obj %t/fit8.s -o %t/fit8.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/overflow8.s -o %t/overflow8.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/fit16.s -o %t/fit16.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/overflow16.s -o %t/overflow16.o
# RUN: ld.lld --got=multigot -shared %t/fit8.o -o %t/fit8.so
# RUN: ld.lld --got=multigot -shared %t/fit16.o -o %t/fit16.so
# RUN: not ld.lld --got=multigot -shared %t/overflow8.o -o %t/overflow8.so 2>&1 | FileCheck %s
# RUN: not ld.lld --got=multigot -shared %t/overflow16.o -o %t/overflow16.so 2>&1 | FileCheck %s
# CHECK: M68k multigot input object exceeds narrow GOT range
## Only the start of a two-word GD entry must fit in the displacement range.
## The last referenced start can be +124 or +32764 respectively.
#--- fit8.s
.text
.altmacro
.macro entry n
.byte a\n@GOTOFF
.endm
.set n,0
.rept 63
entry %n
.set n,n+1
.endr
.byte tls@TLSGD
.type tls,@tls_object
#--- overflow8.s
.text
.altmacro
.macro entry n
.byte a\n@GOTOFF
.endm
.set n,0
.rept 64
entry %n
.set n,n+1
.endr
.byte tls@TLSGD
.type tls,@tls_object
#--- fit16.s
.text
.altmacro
.macro entry n
.word a\n@GOTOFF
.endm
.set n,0
.rept 16383
entry %n
.set n,n+1
.endr
.word tls@TLSGD
.type tls,@tls_object
#--- overflow16.s
.text
.altmacro
.macro entry n
.word a\n@GOTOFF
.endm
.set n,0
.rept 16384
entry %n
.set n,n+1
.endr
.word tls@TLSGD
.type tls,@tls_object
