# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/defs.s -o %t/defs.o
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/plt.s -o %t/plt.o
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/got.s -o %t/got.o
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/direct.s -o %t/direct.o
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/local.s -o %t/local.o
# RUN: not ld.lld -shared %t/defs.o %t/plt.o -o /dev/null 2>&1 | FileCheck %s
# RUN: not ld.lld -pie %t/defs.o %t/got.o -o /dev/null 2>&1 | FileCheck %s
# RUN: not ld.lld %t/defs.o %t/direct.o -o /dev/null 2>&1 | FileCheck %s
# RUN: not ld.lld %t/local.o -o /dev/null 2>&1 | FileCheck %s
# CHECK: M68k does not support GNU IFUNC symbol resolver
#--- defs.s
.text
.hidden resolver
.globl resolver
.type resolver,@gnu_indirect_function
resolver: rts
#--- local.s
.text
.type resolver,@gnu_indirect_function
resolver: rts
 bsr.l resolver@PLT
#--- plt.s
.text
 bsr.l resolver@PLT
#--- got.s
.text
 move.l (resolver@GOTOFF,%a5),%d0
#--- direct.s
.data
.long resolver
