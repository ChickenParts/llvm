# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 %t.o -o %t
# RUN: llvm-readobj --file-headers %t | FileCheck --check-prefix=HDR %s
# RUN: llvm-objdump -d --mattr=+16bit-mode %t | FileCheck --check-prefix=DISASM %s

# HDR: Machine: EM_386

# DISASM: <_start{{&?}}>:
# DISASM-NEXT: {{[0-9a-f]+}}: b8 00 4c {{.*}}movw $0x4c00, %ax
# DISASM-NEXT: {{[0-9a-f]+}}: cd 21 {{.*}}int $0x21

.globl _start
_start:
  movw $0x4c00, %ax
  int $0x21
