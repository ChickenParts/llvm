# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

.text
.p2align 4
.globl dos32_context_switch
.type dos32_context_switch,@function
dos32_context_switch:
  pushl %ebp
  pushl %ebx
  pushl %esi
  pushl %edi

  movl 20(%esp), %eax
  movl %esp, (%eax)
  movl 24(%esp), %edx
  movl (%edx), %esp

  popl %edi
  popl %esi
  popl %ebx
  popl %ebp
  retl
.size dos32_context_switch, .-dos32_context_switch

.section .note.GNU-stack,"",@progbits
