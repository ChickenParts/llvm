# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k -filetype=obj %s -o %t.o
# RUN: ld.lld -shared --check-dynamic-relocations %t.o -o %t.so
# RUN: llvm-readobj -r %t.so | FileCheck %s
# CHECK: R_68K_8 external 0x100
# CHECK: R_68K_8 external 0xFF
# CHECK: R_68K_16 external 0xFFFF
.data
.byte external+256
.byte external+255
.short external+65535
