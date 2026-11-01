# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t.o
# RUN: ld.lld -o %t %t.o
# RUN: llvm-objdump -s -j .text %t | FileCheck %s

# CHECK: 20289000 20289004 20300170 ffff9004
.text
.globl _start
_start:
  move.l (tls@TPOFF,%a0), %d0
  move.l (tls+4@TPOFF,%a0), %d0
  move.l (tls+4@TPOFF:l,%a0), %d0
.section .tdata,"awT",@progbits
.globl tls
.type tls,@tls_object
tls:
  .long 0
  .long 0
