# RUN: llvm-mc -triple ia16-none-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj -h -r %t.o | FileCheck %s
# RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=FARCALL-RELOCS
# RUN: llvm-objdump -s --section=.text %t.o | FileCheck %s --check-prefix=FARCALL-BYTES
# RUN: llvm-objdump -s --section=.data %t.o | FileCheck %s --check-prefix=DATA-BYTES
# RUN: llvm-objcopy %t.o %t.copy.o
# RUN: llvm-objdump -s --section=.data %t.copy.o | FileCheck %s --check-prefix=DATA-BYTES
# RUN: llvm-readobj -r %t.copy.o | FileCheck %s --check-prefix=RELOCS
# RUN: llvm-readobj -r %t.copy.o | FileCheck %s --check-prefix=FARCALL-RELOCS

# CHECK: Machine: EM_386
# CHECK: R_386_32 external
# CHECK: R_386_16 external
# CHECK-NEXT: {{.*}}R_386_SUB16 external_base
# CHECK-NEXT: {{.*}}R_386_SEG16 external_base
# CHECK-NEXT: {{.*}}R_386_32 external
# CHECK-NEXT: {{.*}}R_386_SUB32 external_base
# RELOCS: R_386_32 external
# RELOCS: R_386_16 external
# RELOCS-NEXT: {{.*}}R_386_SUB16 external_base
# RELOCS-NEXT: {{.*}}R_386_SEG16 external_base
# RELOCS-NEXT: {{.*}}R_386_32 external
# RELOCS-NEXT: {{.*}}R_386_SUB32 external_base

# FARCALL-RELOCS: R_386_16 far_target
# FARCALL-RELOCS-NEXT: {{.*}}R_386_SUB16 far_target!
# FARCALL-RELOCS-NEXT: {{.*}}R_386_SEG16 far_target!

# The REL addend belongs in the offset bytes, not in the segment field.
# FARCALL-BYTES: Contents of section .text:
# FARCALL-BYTES-NEXT: 0000 9a050000 00

.text
lcallw $"far_target!"@SEG16, $far_target+5

.data
.long external
.word external + 5
.reloc .-2, R_386_SUB16, external_base
.word 0
.reloc .-2, R_386_SEG16, external_base
.long external + 7
.reloc .-4, R_386_SUB32, external_base

# DATA-BYTES: Contents of section .data:
# DATA-BYTES-NEXT: 0000 00000000 05000000 07000000
