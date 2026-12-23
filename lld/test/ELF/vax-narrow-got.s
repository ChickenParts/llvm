# REQUIRES: vax
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: ld.lld -m elf32vax -shared -z now -z text %t.o -o %t.so
# RUN: llvm-readobj --dyn-relocations %t.so | FileCheck %s --check-prefix=DYN
# RUN: llvm-objdump -d %t.so | FileCheck %s --check-prefix=CODE

# DYN: R_VAX_GLOB_DAT ext_byte 0x0
# DYN-NEXT: {{.*}}R_VAX_GLOB_DAT ext_word 0x0

# Byte and word accesses use a long displacement into a GOT slot. LLD
# changes the PC-relative operand specifier to deferred mode (0xff).
# CODE: 9a ff {{.*}} movzbl *{{[0-9-]+}}(%pc), %r0
# CODE: 3c ff {{.*}} movzwl *{{[0-9-]+}}(%pc), %r1
# CODE: 90 50 ff {{.*}} movb %r0, *{{[0-9-]+}}(%pc)
# CODE: b0 51 ff {{.*}} movw %r1, *{{[0-9-]+}}(%pc)

.text
movzbl ext_byte@GOT32, %r0
movzwl ext_word@GOT32, %r1
movb %r0, ext_byte@GOT32
movw %r1, ext_word@GOT32
