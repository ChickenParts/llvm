# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -filetype=obj -triple=i386-unknown-none %t/base.s -o %t/base.o
# RUN: llvm-mc -filetype=obj -triple=i386-unknown-none %t/use.s -o %t/use.o
# RUN: llvm-mc -filetype=obj -triple=i386-unknown-none %t/arena.s -o %t/arena.o
# RUN: llvm-ar rcs %t/arena.a %t/arena.o
# RUN: ld.lld -m elf_i386 -T %S/../../../llvm/utils/dos32/native/payload.ld --oformat=binary -Map=%t/none.map %t/base.o %t/arena.a -o %t/none
# RUN: ld.lld -m elf_i386 --defsym=__dos32_mmap_size=0x4000000 -T %S/../../../llvm/utils/dos32/native/payload.ld --oformat=binary -Map=%t/none64.map %t/base.o %t/arena.a -o %t/none64
# RUN: cmp %t/none %t/none64
# RUN: FileCheck %s --check-prefix=NONE < %t/none.map
# RUN: ld.lld -m elf_i386 -T %S/../../../llvm/utils/dos32/native/payload.ld --oformat=binary -Map=%t/default.map %t/base.o %t/use.o %t/arena.a -o %t/default
# RUN: FileCheck %s --check-prefix=DEFAULT < %t/default.map
# RUN: ld.lld -m elf_i386 --defsym=__dos32_mmap_size=0x1000 -T %S/../../../llvm/utils/dos32/native/payload.ld --oformat=binary -Map=%t/min.map %t/base.o %t/use.o %t/arena.a -o %t/min
# RUN: FileCheck %s --check-prefix=MIN < %t/min.map
# RUN: ld.lld -m elf_i386 --defsym=__dos32_mmap_size=0x4000000 -T %S/../../../llvm/utils/dos32/native/payload.ld --oformat=binary -Map=%t/large.map %t/base.o %t/use.o %t/arena.a -o %t/large
# RUN: FileCheck %s --check-prefix=LARGE < %t/large.map
# RUN: not ld.lld -m elf_i386 --defsym=__dos32_mmap_size=0 -T %S/../../../llvm/utils/dos32/native/payload.ld --oformat=binary %t/base.o %t/use.o %t/arena.a -o %t/bad 2>&1 | FileCheck %s --check-prefix=BAD
# RUN: not ld.lld -m elf_i386 --defsym=__dos32_mmap_size=0x1001 -T %S/../../../llvm/utils/dos32/native/payload.ld --oformat=binary %t/base.o %t/use.o %t/arena.a -o %t/bad 2>&1 | FileCheck %s --check-prefix=BAD
# RUN: not ld.lld -m elf_i386 --defsym=__dos32_mmap_size=0x80000000 -T %S/../../../llvm/utils/dos32/native/payload.ld --oformat=binary %t/base.o %t/use.o %t/arena.a -o %t/bad 2>&1 | FileCheck %s --check-prefix=BAD
# RUN: not ld.lld -m elf_i386 --defsym=__dos32_mmap_size=0x7ffff000 -T %S/../../../llvm/utils/dos32/native/payload.ld --oformat=binary %t/base.o %t/use.o %t/arena.a -o %t/bad 2>&1 | FileCheck %s --check-prefix=OVERFLOW
# NONE: {{[0-9a-f]+}} {{[0-9a-f]+}} 0 1 .dos32.mmap
# DEFAULT: {{[0-9a-f]+}} {{[0-9a-f]+}} 1000 1 . += DEFINED(__llvm_libc_dos_mmap_arena)
# DEFAULT: {{[0-9a-f]+}} {{[0-9a-f]+}} 1000000 4096 .dos32.mmap
# MIN: {{[0-9a-f]+}} {{[0-9a-f]+}} 1 1 . += DEFINED(__llvm_libc_dos_mmap_arena)
# MIN: {{[0-9a-f]+}} {{[0-9a-f]+}} 1000 4096 .dos32.mmap
# LARGE: {{[0-9a-f]+}} {{[0-9a-f]+}} 4000 1 . += DEFINED(__llvm_libc_dos_mmap_arena)
# LARGE: {{[0-9a-f]+}} {{[0-9a-f]+}} 4000000 4096 .dos32.mmap
# BAD: invalid DOS32 mmap size
# OVERFLOW: DOS32 image is too large
#--- base.s
.section .text.dos32.loader,"ax"
.byte 0
.section .dos32.header,"a"
.zero 12
.section .text._start,"ax"
.globl _start
_start:
 ret
#--- use.s
.section .data,"aw"
.long __llvm_libc_dos_mmap_arena
#--- arena.s
.section .dos32.mmap,"aw",@nobits
.balign 4096
.globl __llvm_libc_dos_mmap_arena
__llvm_libc_dos_mmap_arena:
.zero 1
