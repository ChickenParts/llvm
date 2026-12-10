# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d %t.o | FileCheck %s --check-prefix=DIS
# RUN: llvm-mc -triple=vax-unknown-elf %s | llvm-mc -triple=vax-unknown-elf -show-encoding | FileCheck %s --check-prefix=RT
# RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=REL

# Register-indirect, auto-decrement, deferred, and indexed forms use the VAX
# operand-specifier grammar and bytes accepted by GNU VAX binutils 2.45.

movl (%r1), %r2
# ENC: movl (%r1), %r2{{.*}}encoding: [0xd0,0x61,0x52]
# DIS: movl (%r1), %r2
# RT: movl (%r1), %r2{{.*}}encoding: [0xd0,0x61,0x52]

movl -(%sp), %r2
# ENC: movl -(%sp), %r2{{.*}}encoding: [0xd0,0x7e,0x52]
# DIS: movl -(%sp), %r2
# RT: movl -(%sp), %r2{{.*}}encoding: [0xd0,0x7e,0x52]

movl *%r1, %r2
# ENC: movl (%r1), %r2{{.*}}encoding: [0xd0,0x61,0x52]
# DIS: movl (%r1), %r2
# RT: movl (%r1), %r2{{.*}}encoding: [0xd0,0x61,0x52]

movl *(%r1), %r2
# ENC: movl *0(%r1), %r2{{.*}}encoding: [0xd0,0xb1,0x00,0x52]
# DIS: movl *0(%r1), %r2
# RT: movl *0(%r1), %r2{{.*}}encoding: [0xd0,0xb1,0x00,0x52]

movl *(%r1)+, %r2
# ENC: movl *(%r1)+, %r2{{.*}}encoding: [0xd0,0x91,0x52]
# DIS: movl *(%r1)+, %r2
# RT: movl *(%r1)+, %r2{{.*}}encoding: [0xd0,0x91,0x52]

movl *4(%r1), %r2
# ENC: movl *4(%r1), %r2{{.*}}encoding: [0xd0,0xb1,0x04,0x52]
# DIS: movl *4(%r1), %r2
# RT: movl *4(%r1), %r2{{.*}}encoding: [0xd0,0xb1,0x04,0x52]

movl *$0x1234, %r2
# ENC: movl 4660, %r2{{.*}}encoding: [0xd0,0x9f,0x34,0x12,0x00,0x00,0x52]
# DIS: movl 4660, %r2
# RT: movl 4660, %r2{{.*}}encoding: [0xd0,0x9f,0x34,0x12,0x00,0x00,0x52]

movl (%r1)[%r3], %r2
# ENC: movl (%r1)[%r3], %r2{{.*}}encoding: [0xd0,0x43,0x61,0x52]
# DIS: movl (%r1)[%r3], %r2
# RT: movl (%r1)[%r3], %r2{{.*}}encoding: [0xd0,0x43,0x61,0x52]

movl 4(%r1)[%r3], %r2
# ENC: movl 4(%r1)[%r3], %r2{{.*}}encoding: [0xd0,0x43,0xa1,0x04,0x52]
# DIS: movl 4(%r1)[%r3], %r2
# RT: movl 4(%r1)[%r3], %r2{{.*}}encoding: [0xd0,0x43,0xa1,0x04,0x52]

movl 4[%r3], %r0
# ENC: movl 4[%r3], %r0{{.*}}encoding: [0xd0,0x43,0x9f,0x04,0x00,0x00,0x00,0x50]
# DIS: movl 4[%r3], %r0
# RT: movl 4[%r3], %r0{{.*}}encoding: [0xd0,0x43,0x9f,0x04,0x00,0x00,0x00,0x50]

movl *4[%r3], %r0
# ENC: movl 4[%r3], %r0{{.*}}encoding: [0xd0,0x43,0x9f,0x04,0x00,0x00,0x00,0x50]
# RT: movl 4[%r3], %r0{{.*}}encoding: [0xd0,0x43,0x9f,0x04,0x00,0x00,0x00,0x50]

movl *$0x1234[%r3], %r2
# ENC: movl 4660[%r3], %r2{{.*}}encoding: [0xd0,0x43,0x9f,0x34,0x12,0x00,0x00,0x52]
# DIS: movl 4660[%r3], %r2
# RT: movl 4660[%r3], %r2{{.*}}encoding: [0xd0,0x43,0x9f,0x34,0x12,0x00,0x00,0x52]

# PC-relative displacement and indexing by a general register remain valid.
movl 4(%pc)[%r3], %r2
# ENC: movl 4(%pc)[%r3], %r2{{.*}}encoding: [0xd0,0x43,0xaf,0x04,0x52]
# DIS: movl 4(%pc)[%r3], %r2
# RT: movl 4(%pc)[%r3], %r2{{.*}}encoding: [0xd0,0x43,0xaf,0x04,0x52]

movl *0(%pc), %r2
# ENC: movl *0(%pc), %r2{{.*}}encoding: [0xd0,0xbf,0x00,0x52]
# DIS: movl *0(%pc), %r2
# RT: movl *0(%pc), %r2{{.*}}encoding: [0xd0,0xbf,0x00,0x52]

movl (%pc)+, %r2
# ENC: movl $0, %r2{{.*}}encoding: [0xd0,0x00,0x52]
# DIS: movl $0, %r2
# RT: movl $0, %r2{{.*}}encoding: [0xd0,0x00,0x52]

movl *(%pc)+, %r2
# ENC: movl 0, %r2{{.*}}encoding: [0xd0,0x9f,0x00,0x00,0x00,0x00,0x52]
# DIS: movl 0, %r2
# RT: movl 0, %r2{{.*}}encoding: [0xd0,0x9f,0x00,0x00,0x00,0x00,0x52]

movl -(4), %r0
# ENC: movl -4, %r0{{.*}}encoding: [0xd0,0x9f,0xfc,0xff,0xff,0xff,0x50]
# DIS: movl 4294967292, %r0
# RT: movl -4, %r0{{.*}}encoding: [0xd0,0x9f,0xfc,0xff,0xff,0xff,0x50]

.globl external_source
movl *external_source, %r2
# ENC: movl *external_source, %r2{{.*}}encoding: [0xd0,0xff,A,A,A,A,0x52]
# ENC-NEXT: # fixup A - offset: 2, value: external_source, kind: FIXUP_VAX_PC32
# REL: R_VAX_PC32 external_source 0x0
# RT: movl *external_source, %r2{{.*}}encoding: [0xd0,0xff,A,A,A,A,0x52]
