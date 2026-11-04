# REQUIRES: x86
# `<emulation>_chickenos` makes lld stamp ELFOSABI_CHICKENOS (42) whatever the inputs say.
# RUN: llvm-mc -filetype=obj -triple=x86_64-unknown-linux %s -o %t.o
# RUN: ld.lld -m elf_x86_64_chickenos %t.o -o %t
# RUN: llvm-readobj -h %t | FileCheck %s
# RUN: ld.lld -m elf_x86_64 %t.o -o %t.plain
# RUN: llvm-readobj -h %t.plain | FileCheck %s --check-prefix=PLAIN
# CHECK: OS/ABI: {{.*}}0x2A
# PLAIN: OS/ABI: SystemV (0x0)
.globl _start
_start:
  ret
