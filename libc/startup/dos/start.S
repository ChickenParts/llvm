// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

.section .text._start,"ax",@progbits
.code32
.globl _start
.type _start,@function
_start:
#ifdef LLVM_LIBC_DOS32_DEBUG_START
  // The DPMI host has installed the application selectors. Hold this context
  // until a debugger has loaded the symbols and can set the resume PC.
.globl __dos32_debug_gate
__dos32_debug_gate:
  jmp __dos32_debug_gate
.globl __dos32_debug_resume
__dos32_debug_resume:
#endif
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
