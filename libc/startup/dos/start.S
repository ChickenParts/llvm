// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

.section .text._start,"ax",@progbits
.code32
.globl _start
.type _start,@function
_start:
  // BX contains the real-mode paragraph corresponding to the data selector.
  movw %bx, __llvm_libc_dos_data_segment
  cld
  call main
  subl $12, %esp
  pushl %eax
  call _Exit
  ud2
.size _start, .-_start

.section .note.GNU-stack,"",@progbits
