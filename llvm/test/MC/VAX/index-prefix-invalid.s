# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d %t.o | FileCheck %s

# A second index prefix is invalid. The decoder must reject it without
# recursing through a malformed chain of prefixes.
.byte 0xd0, 0x43, 0x44, 0x61, 0x52
# CHECK-COUNT-5: <unknown>
