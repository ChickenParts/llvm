# RUN: llvm-mc -triple ia16-none-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj -h -r %t.o | FileCheck %s
# RUN: llvm-objcopy %t.o %t.copy.o
# RUN: llvm-readobj -r %t.copy.o | FileCheck %s --check-prefix=RELOCS

# CHECK: Machine: EM_386
# CHECK: R_386_32 external 0x0
# CHECK: R_386_16 external 0x0
# CHECK-NEXT: {{.*}}R_386_SUB16 external_base 0x0
# CHECK-NEXT: {{.*}}R_386_SEG16 external_base 0x0
# CHECK-NEXT: {{.*}}R_386_32 external 0x0
# CHECK-NEXT: {{.*}}R_386_SUB32 external_base 0x0
# RELOCS: R_386_32 external 0x0
# RELOCS: R_386_16 external 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB16 external_base 0x0
# RELOCS-NEXT: {{.*}}R_386_SEG16 external_base 0x0
# RELOCS-NEXT: {{.*}}R_386_32 external 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB32 external_base 0x0

.data
.long external
.word external + 5
.reloc .-2, R_386_SUB16, external_base
.word 0
.reloc .-2, R_386_SEG16, external_base
.long external + 7
.reloc .-4, R_386_SUB32, external_base
