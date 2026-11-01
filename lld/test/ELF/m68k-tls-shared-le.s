# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k -filetype=obj %s -o %t.o
# RUN: not ld.lld -shared %t.o -o /dev/null 2>&1 | FileCheck %s
# CHECK: relocation R_68K_TLS_LE16 against local cannot be used with -shared
.text
  move.l (local@TPOFF,%a0), %d0
.section .tdata,"awT",@progbits
.type local,@tls_object
local: .long 0
