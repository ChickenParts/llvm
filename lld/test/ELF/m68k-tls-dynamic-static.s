# RUN: llvm-mc -triple=m68k -filetype=obj %s -o %t.o
# RUN: ld.lld -o %t %t.o
# RUN: llvm-objdump -s -j .text -j .got %t | FileCheck %s
# RUN: ld.lld -pie --section-start=.dynamic=0x3000 -o %t.pie %t.o
# RUN: llvm-objdump -s -j .text -j .got %t.pie | FileCheck %s --check-prefix=PIE
# CHECK: 41e80008 41e80008 41e80008 43ea0000
# CHECK-NEXT: {{[0-9a-f]+}} 43ea0000 43ea0000 20288000 20288004
# CHECK: 00000001 00000000 00000001 ffff8000
# PIE: 41e8000c 41e8000c 41e8000c 43ea0004
# PIE-NEXT: {{[0-9a-f]+}} 43ea0004 43ea0004 20288000 20288004
# PIE: 00003000 00000001 00000000 00000001
# PIE-NEXT: {{[0-9a-f]+}} ffff8000
.text
.globl _start
_start:
  lea (tls@TLSGD,%a0), %a0
  lea (tls+4@TLSGD,%a0), %a0
  lea (tls+65536@TLSGD,%a0), %a0
  lea (tls@TLSLDM,%a2), %a1
  lea (tls+4@TLSLDM,%a2), %a1
  lea (tls+65536@TLSLDM,%a2), %a1
  move.l (tls@TLSLD,%a0), %d0
  move.l (tls+4@TLSLD,%a0), %d0
.section .tdata,"awT",@progbits
.globl tls
.type tls,@tls_object
tls: .long 0
