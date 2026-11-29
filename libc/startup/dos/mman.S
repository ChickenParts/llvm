// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "startup.h"

.text
.code32
.globl __llvm_libc_dos_set_page_attributes
.type __llvm_libc_dos_set_page_attributes,@function
__llvm_libc_dos_set_page_attributes:
  pushl %ebx
  pushl %esi
  pushl %es
  pushl %ds
  popl %es
  movl 16(%esp), %esi              // DPMI image allocation handle.
  movl 20(%esp), %ebx              // Offset in the image block.
  movl 24(%esp), %edx              // ES:EDX points to one attribute word.
  movl $1, %ecx
  movl $0x0507, %eax
  int $0x31
  jc .Lpage_error
  xorl %eax, %eax
  jmp .Lpage_return
.Lpage_error:
  movzwl %ax, %eax
  orl $0x10000, %eax               // Keep failure distinct even if AX is zero.
.Lpage_return:
  popl %es
  popl %esi
  popl %ebx
  ret
.size __llvm_libc_dos_set_page_attributes, .-__llvm_libc_dos_set_page_attributes

// Its separate archive member keeps the reserve out of images without mmap.
.section .dos32.mmap,"aw",@nobits
.balign DOS32_PAGE_SIZE
.globl __llvm_libc_dos_mmap_arena
__llvm_libc_dos_mmap_arena:
  .zero 1  // Archive extraction marker; dos32.ld sizes the NOBITS arena.

.section .note.GNU-stack,"",@progbits
