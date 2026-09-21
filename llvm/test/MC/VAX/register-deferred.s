# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d %t.o | FileCheck %s --check-prefix=DISASM

calls $65,(%r4)
# CHECK: encoding: [0xfb,0x8f,0x41,0x00,0x00,0x00,0x64]
# DISASM: calls $65, (%r4)
movl (%r4),%r1
# CHECK: encoding: [0xd0,0x64,0x51]
# DISASM: movl (%r4), %r1
movl %r1,(%r4)
# CHECK: encoding: [0xd0,0x51,0x64]
# DISASM: movl %r1, (%r4)
movab (%ap),%r2
# CHECK: encoding: [0x9e,0x6c,0x52]
# DISASM: movab (%ap), %r2
movl (%pc),%r0
# CHECK: encoding: [0xd0,0x6f,0x50]
# DISASM: movl (%pc), %r0
