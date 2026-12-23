# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj -r -s %t.o | FileCheck %s

.text
movab remote@TLSGD32, %r0
addl3 %r0, remote@GOTTPREL32, %r1
.data
.long remote@DTPMOD32
.long remote@DTPREL32+4

# CHECK: R_VAX_TLSGD32 remote 0x0
# CHECK: R_VAX_GOTTPREL32 remote 0x0
# CHECK: R_VAX_DTPMOD32 remote 0x0
# CHECK: R_VAX_DTPREL32 remote 0x4
# CHECK: Name: remote
# CHECK: Type: TLS
