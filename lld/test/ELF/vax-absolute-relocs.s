# REQUIRES: vax
# RUN: llvm-mc -filetype=obj -triple=vax-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf32vax --image-base=0 -Ttext=0x1000 -e start --defsym=target=0x1000 --defsym=target16=0xffff --defsym=target8=0xff %t.o -o %t.low
# RUN: llvm-readobj -x .data %t.low | FileCheck %s --check-prefix=LOW
# RUN: ld.lld -m elf32vax --image-base=0 -Ttext=0x1000 -e start --defsym=target=0x7fffffff --defsym=target16=0xffff --defsym=target8=0xff %t.o -o %t.signed-max
# RUN: llvm-readobj -x .data %t.signed-max | FileCheck %s --check-prefix=SIGNED-MAX
# RUN: ld.lld -m elf32vax --image-base=0 -Ttext=0x1000 -e start --defsym=target=0x80000000 --defsym=target16=0xffff --defsym=target8=0xff %t.o -o %t.signed-min
# RUN: llvm-readobj -x .data %t.signed-min | FileCheck %s --check-prefix=SIGNED-MIN
# RUN: ld.lld -m elf32vax --image-base=0 -Ttext=0x1000 -e start --defsym=target=0x80400000 --defsym=target16=0xffff --defsym=target8=0xff %t.o -o %t.high
# RUN: llvm-readobj -x .data %t.high | FileCheck %s --check-prefix=HIGH
# RUN: ld.lld -m elf32vax --image-base=0 -Ttext=0x1000 -e start --defsym=target=0xfffffffc --defsym=target16=0xffff --defsym=target8=0xff %t.o -o %t.wrap
# RUN: llvm-readobj -x .data %t.wrap | FileCheck %s --check-prefix=WRAP
# RUN: not ld.lld -m elf32vax --image-base=0 -Ttext=0x1000 -e start --defsym=target=0x1000 --defsym=target16=0xffff --defsym=target8=0x100 %t.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=OVERFLOW8
# RUN: not ld.lld -m elf32vax --image-base=0 -Ttext=0x1000 -e start --defsym=target=0x1000 --defsym=target16=0x10000 --defsym=target8=0xff %t.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=OVERFLOW16

# Absolute 32-bit relocations write modulo 2^32, including values represented
# internally as sign-extended VAX addresses. Narrow absolute relocations retain
# their signed-or-unsigned range checks.

# LOW: 0x{{[0-9a-f]+}} 00100000 04100000 fc0f0000 ffffff00
# SIGNED-MAX: 0x{{[0-9a-f]+}} ffffff7f 03000080 fbffff7f ffffff00
# SIGNED-MIN: 0x{{[0-9a-f]+}} 00000080 04000080 fcffff7f ffffff00
# HIGH: 0x{{[0-9a-f]+}} 00004080 04004080 fcff3f80 ffffff00
# WRAP: 0x{{[0-9a-f]+}} fcffffff 00000000 f8ffffff ffffff00
# OVERFLOW8: R_VAX_8 out of range: 256
# OVERFLOW16: R_VAX_16 out of range: 65536

.text
.globl start
start:
ret

.data
.long target
.long target+4
.long target-4
.short target16
.byte target8
.byte 0
