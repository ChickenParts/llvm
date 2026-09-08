# REQUIRES: x86
# RUN: llvm-mc -triple ia16-none-elf -filetype=obj %s -o %t.o
# RUN: llvm-readelf -h %t.o | FileCheck %s --check-prefix=HEADER
# RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOCS
# RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=FARCALL-RELOCS
# RUN: ld.lld -m elf_ia16 -Ttext=0x11200 -Tdata=0x2000 \
# RUN:   --defsym=low_abs=0x1000 --defsym=high_abs=0x18000 %t.o -o %t
# RUN: llvm-readelf -h %t | FileCheck %s --check-prefix=HEADER
# RUN: llvm-objdump -s --section=.data %t | FileCheck %s --check-prefix=DATA
# RUN: llvm-objdump -s --section=.farcall %t | FileCheck %s --check-prefix=FARCALL

# HEADER: Machine: Intel 80386
# RELOCS: R_386_32 target 0x0
# RELOCS-NEXT: {{.*}}R_386_16 target 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB16 target_base 0x0
# RELOCS-NEXT: {{.*}}R_386_SEG16 target_base 0x0
# RELOCS-NEXT: {{.*}}R_386_32 target 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB32 target_base 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB16 target_base 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB32 target_base 0x0
# RELOCS-NEXT: {{.*}}R_386_16 low_abs 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB16 high_abs 0x0
# RELOCS-NEXT: {{.*}}R_386_32 low_abs 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB32 high_abs 0x0
# FARCALL-RELOCS: Section ({{.*}}) .rel.farcall {
# FARCALL-RELOCS-NEXT: {{.*}}R_386_16 target 0x0
# FARCALL-RELOCS-NEXT: {{.*}}R_386_SUB16 target! 0x0
# FARCALL-RELOCS-NEXT: {{.*}}R_386_SEG16 target! 0x0
# DATA: Contents of section .data:
# DATA-NEXT: 2000 34120100 39002011 3b000000 002e00ee
# DATA-NEXT: 2010 fe3f0090 0090feff
# FARCALL: Contents of section .farcall:
# FARCALL-NEXT: {{[0-9a-f]+}} 9a390020 11

.text
.globl target_base
target_base:
  .space 0x34
.globl target
target:
  nop

.globl low_abs
.globl high_abs

.data
.long target
.word target + 5
.reloc .-2, R_386_SUB16, target_base
.word 0
.reloc .-2, R_386_SEG16, target_base
.long target + 7
.reloc .-4, R_386_SUB32, target_base

# Standalone subtraction relocations consume the existing in-place value.
.word 0x4000
.reloc .-2, R_386_SUB16, target_base
.long 0x40000000
.reloc .-4, R_386_SUB32, target_base

# A negative difference outside the signed 16-bit range is still a valid REL
# chain.  The result is truncated only after both relocations are applied.
.word 0
.reloc .-2, R_386_16, low_abs
.reloc .-2, R_386_SUB16, high_abs
.long 0
.reloc .-4, R_386_32, low_abs
.reloc .-4, R_386_SUB32, high_abs

# The LLVM producer leaves target! undefined until definition-side GNU
# auxiliary sections are implemented. elf_ia16 derives the paragraph base from
# target's output section while preserving normal handling for defined auxes.
.section .farcall,"ax",@progbits
lcallw $"target!"@SEG16, $target+5
