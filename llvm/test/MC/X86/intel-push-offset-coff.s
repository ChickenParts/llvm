# RUN: llvm-mc -triple=i386-pc-windows-gnu -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations %t | FileCheck %s --check-prefix=COFF
# RUN: llvm-objdump -d %t | FileCheck %s --check-prefix=DIS
# RUN: llvm-mc -triple=i386-unknown-linux-gnu -filetype=obj %s -o %t.elf
# RUN: llvm-readobj --relocations %t.elf | FileCheck %s --check-prefix=ELF
.intel_syntax noprefix
.text
.globl _f
_f:
  push offset _x
  push offset _x + 4
  push 42
  ret
# COFF: 0x1 IMAGE_REL_I386_DIR32 _x
# COFF: 0x6 IMAGE_REL_I386_DIR32 _x
# ELF: 0x1 R_386_32 _x
# ELF: 0x6 R_386_32 _x
# DIS: 68 00 00 00 00
# DIS: 68 04 00 00 00
# DIS: 6a 2a
