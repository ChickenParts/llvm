# RUN: llvm-mc -triple=m68k -filetype=obj %s -o %t.o
# RUN: not ld.lld -o %t %t.o 2>&1 | FileCheck %s
# CHECK: R_68K_TLS_LDO16 out of range: 32768
.text
.globl _start
_start:
  move.l (tls+65536@TLSLD,%a0), %d0
.section .tdata,"awT",@progbits
.globl tls
.type tls,@tls_object
tls: .long 0
