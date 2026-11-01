# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k -filetype=obj %t/defs.s -o %t/defs.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/a.s -o %t/a.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/b.s -o %t/b.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/direct.s -o %t/direct.o
# RUN: llvm-mc -triple=m68k -filetype=obj %t/preempt.s -o %t/preempt.o
# RUN: ld.lld -m m68kchickenos --got=multigot -shared %t/defs.o %t/a.o %t/b.o -o %t.got.so
# RUN: llvm-readobj -r %t.got.so | FileCheck --check-prefix=GOT %s
# RUN: llvm-readelf -x .rela.dyn %t.got.so | FileCheck --check-prefix=RAW %s
# RUN: ld.lld -m m68kchickenos --got=multigot -pie --no-dynamic-linker -e 0 %t/defs.o %t/a.o %t/b.o -o %t.got.pie
# RUN: llvm-readobj -r %t.got.pie | FileCheck --check-prefix=GOT %s
# RUN: ld.lld -m m68kchickenos --got=multigot -static -e 0 %t/defs.o %t/a.o %t/b.o -o %t.got.exe
# RUN: llvm-readobj -r %t.got.exe | FileCheck --check-prefix=GOT %s
# RUN: ld.lld -m m68kchickenos --got=multigot -shared %t/defs.o %t/a.o %t/b.o %t/direct.o -o %t.direct.so
# RUN: llvm-readobj -r %t.direct.so | FileCheck --check-prefix=DIRECT %s
# RUN: ld.lld -m m68kchickenos --got=multigot -shared %t/preempt.o %t/a.o %t/b.o -o %t.preempt.so
# RUN: llvm-readobj -r %t.preempt.so | FileCheck --check-prefix=PREEMPT %s
## The two input objects cannot share a table. Each has an IRELATIVE slot
## using the original resolver addend, in addition to the canonical IGOT slot.
# GOT: R_68K_CHICKENOS_IRELATIVE - [[RESOLVER:0x[0-9A-F]+]]
# GOT-COUNT-2: R_68K_CHICKENOS_IRELATIVE - [[RESOLVER]]
# GOT-NOT: R_68K_CHICKENOS_IRELATIVE -
# RAW-COUNT-3: 0000002b
## A direct reference canonicalizes the symbol to an IPLT entry; both table
## slots and the direct pointer must receive that same canonical address.
# DIRECT: R_68K_RELATIVE - [[IPLT:0x[0-9A-F]+]]
# DIRECT-COUNT-3: R_68K_RELATIVE - [[IPLT]]
# DIRECT: R_68K_CHICKENOS_IRELATIVE -
# PREEMPT-COUNT-3: R_68K_GLOB_DAT resolver
# PREEMPT-NOT: R_68K_GLOB_DAT resolver
# Combined ChickenOS IFUNC and multigot fixture. Assemble separately.
#--- defs.s
.text
.hidden resolver
.globl resolver
.type resolver,@gnu_indirect_function
resolver: rts
#--- a.s
.text
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.word resolver@GOTOFF
.altmacro
.macro entry n
.byte a\n@GOTOFF
.set a\n,0x1000+\n
.endm
.set n,0
.rept 33
entry %n
.set n,n+1
.endr
#--- b.s
.text
.long _GLOBAL_OFFSET_TABLE_@GOTPCREL
.word resolver@GOTOFF
.altmacro
.macro entry n
.byte b\n@GOTOFF
.set b\n,0x2000+\n
.endm
.set n,0
.rept 33
entry %n
.set n,n+1
.endr
#--- direct.s
.data
.long resolver
#--- preempt.s
.text
.globl resolver
.type resolver,@gnu_indirect_function
resolver: rts
