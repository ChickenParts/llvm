# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=vax-unknown-elf %s | llvm-mc -triple=vax-unknown-elf -show-encoding | FileCheck %s
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d %t.o | FileCheck %s --check-prefix=DISASM

# MTPR accepts memory inputs and MFPR accepts a memory destination.
mtpr (%r1), (%r2)
# CHECK: mtpr (%r1), (%r2){{.*}}encoding: [0xda,0x61,0x62]
# DISASM: mtpr (%r1), (%r2)

mfpr $18, (%r0)
# CHECK: mfpr $18, (%r0){{.*}}encoding: [0xdb,0x12,0x60]
# DISASM: mfpr $18, (%r0)
