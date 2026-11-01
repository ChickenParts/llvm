# RUN: llvm-mc -triple=m68k -filetype=obj %s -o %t.o
# RUN: ld.lld -o %t %t.o
# RUN: llvm-objdump -s -j .text -j .got %t | FileCheck %s
# CHECK: 24680000 24680000 24680000 24680004
# CHECK: ffff9000 ffff9004
.text
.globl _start
_start:
  move.l (tls@GOTTPOFF,%a0), %a2
  move.l (tls+4@GOTTPOFF,%a0), %a2
  move.l (tls+65536@GOTTPOFF,%a0), %a2
  move.l (tls2@GOTTPOFF,%a0), %a2
.section .tdata,"awT",@progbits
.globl tls
.type tls,@tls_object
tls: .long 0
.globl tls2
.type tls2,@tls_object
tls2: .long 0
