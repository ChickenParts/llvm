# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 %t.o -o %t
# RUN: llvm-readobj --file-headers %t | FileCheck --check-prefix=HDR %s
# RUN: llvm-objdump -d %t | FileCheck --check-prefix=DISASM %s

# HDR: Machine: EM_IA16

# DISASM: <_start>:

.globl _start
_start:
  movw $0x4c00, %ax
  int $0x21
