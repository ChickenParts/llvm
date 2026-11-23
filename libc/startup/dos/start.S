// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

.section .text._start,"ax",@progbits
.code32
.globl _start
.type _start,@function
_start:
  // BX points to the transfer buffer in real mode. FS:ECX is its PM address.
  movw %bx, __llvm_libc_dos_transfer_segment
  movl %ecx, __llvm_libc_dos_transfer_offset
  cld
  subl $12, %esp
  pushl %esi
  call __llvm_libc_dos_start
  ud2
.size _start, .-_start

.section .note.GNU-stack,"",@progbits
