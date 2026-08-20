# RUN: llvm-mc -triple ia16-none-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj -h -r %t.o | FileCheck %s
# RUN: llvm-objcopy %t.o %t.copy.o
# RUN: llvm-readobj -r %t.copy.o | FileCheck %s --check-prefix=RELOCS

# CHECK: Machine: EM_IA16
# CHECK: R_IA16_32 external 0x0
# CHECK: R_IA16_16 external 0x0
# RELOCS: R_IA16_32 external 0x0
# RELOCS: R_IA16_16 external 0x0

.data
.long external
.word external
