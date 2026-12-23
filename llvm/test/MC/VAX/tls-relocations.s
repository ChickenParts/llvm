# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj -r %t.o | FileCheck %s

.text
addl3 %r0, $var@TPREL32, %r1
addl3 %r0, $var@TPREL32+4, %r2
.long var@TPREL32
.section .tdata,"awT",@progbits
.globl var
.type var,@tls_object
var: .long 1

# CHECK: R_VAX_TPREL32 var 0x0
# CHECK-NEXT: {{.*}}R_VAX_TPREL32 var 0x4
# CHECK-NEXT: {{.*}}R_VAX_TPREL32 var 0x0
