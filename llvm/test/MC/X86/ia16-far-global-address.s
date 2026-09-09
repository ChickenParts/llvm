# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOC
# RUN: llvm-objdump -s --section=.text %t.o | FileCheck %s --check-prefix=BYTES

# Preserve the addend in the offset field and the order of same-field RELs.
movw $far_object-"far_object!"+6, %ax
movw $"far_object!"@SEG16, %dx

# RELOC: 0x1 R_386_16 far_object
# RELOC-NEXT: 0x1 R_386_SUB16 far_object!
# RELOC-NEXT: 0x4 R_386_SEG16 far_object!
# BYTES: Contents of section .text:
# BYTES-NEXT: 0000 b80600ba 0000
