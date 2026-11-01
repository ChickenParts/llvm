# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k -filetype=obj %t/a.s -o %t/a.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/b.s -o %t/b.o
# RUN: ld.lld --got=multigot -shared --section-start=.text=0x1000 --section-start=.got=0x3000 %t/a.o %t/b.o -o %t.so
# RUN: llvm-objdump -s -j .text %t.so | FileCheck %s
## Both GOTPC relocations select 0x3188. The TLS pair starts at +124;
## its second word lies beyond the byte displacement range but is not referenced.
# CHECK: 1000 00002188
# CHECK: 1040 7074784a 00002144 7c
#--- a.s
.text
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.altmacro
.macro entry n
.byte a\n@GOTOFF
.endm
.set n,0
.rept 63
entry %n
.set n,n+1
.endr
#--- b.s
.text
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.byte tls@TLSGD
.type tls,@tls_object
