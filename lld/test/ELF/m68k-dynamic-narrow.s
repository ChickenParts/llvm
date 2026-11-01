# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k -filetype=obj %s -o %t.o
# RUN: not ld.lld -shared %t.o -o /dev/null 2>&1 | FileCheck %s
# CHECK: relocation R_68K_16
.data
local: .long 0
.short local
