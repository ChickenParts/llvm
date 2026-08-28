# REQUIRES: x86
# RUN: llvm-mc -triple ia16-none-elf -filetype=obj %s -o %t.o
# RUN: llvm-readelf -h %t.o | FileCheck %s --check-prefix=HEADER
# RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOCS
# RUN: ld.lld -m elf_ia16 -Ttext=0x11200 -Tdata=0x2000 %t.o -o %t
# RUN: llvm-readelf -h %t | FileCheck %s --check-prefix=HEADER
# RUN: llvm-objdump -s --section=.data %t | FileCheck %s --check-prefix=DATA

# HEADER: Machine: Intel 80386
# RELOCS: R_386_32 target 0x0
# RELOCS: R_386_16 target 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB16 target_base 0x0
# RELOCS-NEXT: {{.*}}R_386_SEG16 target_base 0x0
# RELOCS-NEXT: {{.*}}R_386_32 target 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB32 target_base 0x0
# DATA: Contents of section .data:
# DATA-NEXT: 2000 34120100 39002011 3b000000

.text
.globl target_base
target_base:
  .space 0x34
.globl target
target:
  nop

.data
.long target
.word target + 5
.reloc .-2, R_386_SUB16, target_base
.word 0
.reloc .-2, R_386_SEG16, target_base
.long target + 7
.reloc .-4, R_386_SUB32, target_base
