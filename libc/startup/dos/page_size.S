// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

.text
.code32
.globl __llvm_libc_dos_page_size
.type __llvm_libc_dos_page_size,@function
__llvm_libc_dos_page_size:
  pushl %ebx
  movw $0x0604, %ax
  int $0x31
  jc .Lno_page_size
  movzwl %bx, %eax
  shll $16, %eax
  movw %cx, %ax
  jmp .Lpage_size_return
.Lno_page_size:
  xorl %eax, %eax
.Lpage_size_return:
  popl %ebx
  ret
.size __llvm_libc_dos_page_size, .-__llvm_libc_dos_page_size

.section .note.GNU-stack,"",@progbits
