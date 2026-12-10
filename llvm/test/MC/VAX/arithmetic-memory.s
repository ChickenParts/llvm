# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d %t.o | FileCheck %s --check-prefix=DIS
# RUN: llvm-mc -triple=vax-unknown-elf %s | llvm-mc -triple=vax-unknown-elf -show-encoding | FileCheck %s --check-prefix=ROUNDTRIP

# Memory operands in every source slot keep their VAX addressing specifier.
# These bytes are checked against GNU VAX binutils 2.45.

addl2 (%sp), %sp
# CHECK: addl2 (%sp), %sp{{.*}}encoding: [0xc0,0x6e,0x5e]
# DIS: addl2 (%sp), %sp
# ROUNDTRIP: addl2 (%sp), %sp{{.*}}encoding: [0xc0,0x6e,0x5e]

addl2 (%sp)+, %sp
# CHECK: addl2 (%sp)+, %sp{{.*}}encoding: [0xc0,0x8e,0x5e]
# DIS: addl2 (%sp)+, %sp
# ROUNDTRIP: addl2 (%sp)+, %sp{{.*}}encoding: [0xc0,0x8e,0x5e]

addl2 (%r1)+, %r2
# CHECK: addl2 (%r1)+, %r2{{.*}}encoding: [0xc0,0x81,0x52]
# DIS: addl2 (%r1)+, %r2
# ROUNDTRIP: addl2 (%r1)+, %r2{{.*}}encoding: [0xc0,0x81,0x52]

addl2 4(%sp), %r2
# CHECK: addl2 4(%sp), %r2{{.*}}encoding: [0xc0,0xae,0x04,0x52]
# DIS: addl2 4(%sp), %r2
# ROUNDTRIP: addl2 4(%sp), %r2{{.*}}encoding: [0xc0,0xae,0x04,0x52]

addl2 (%r1), %r2
# CHECK: addl2 (%r1), %r2{{.*}}encoding: [0xc0,0x61,0x52]
# DIS: addl2 (%r1), %r2
# ROUNDTRIP: addl2 (%r1), %r2{{.*}}encoding: [0xc0,0x61,0x52]

subl2 (%r1), %r2
# CHECK: subl2 (%r1), %r2{{.*}}encoding: [0xc2,0x61,0x52]
# DIS: subl2 (%r1), %r2
# ROUNDTRIP: subl2 (%r1), %r2{{.*}}encoding: [0xc2,0x61,0x52]

mull2 (%r1), %r2
# CHECK: mull2 (%r1), %r2{{.*}}encoding: [0xc4,0x61,0x52]
# DIS: mull2 (%r1), %r2
# ROUNDTRIP: mull2 (%r1), %r2{{.*}}encoding: [0xc4,0x61,0x52]
