# RUN: llvm-mc -triple=m68k -filetype=obj %s -o %t.o
# RUN: ld.lld -o %t %t.o
# RUN: llvm-objdump -s -j .text -j .got %t | FileCheck %s
# CHECK: 41e80008 43ea0000 20288000
# CHECK: 00000001 00000000 00000001 ffff8000
.text
.globl _start
_start:
  lea (tls@TLSGD,%a0), %a0
  lea (tls@TLSLDM,%a2), %a1
  move.l (tls@TLSLD,%a0), %d0
.section .tdata,"awT",@progbits
.globl tls
.type tls,@tls_object
tls: .long 0
