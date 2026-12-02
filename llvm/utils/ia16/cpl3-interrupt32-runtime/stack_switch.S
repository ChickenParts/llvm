/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
.code16
.data
.p2align 2
stack_target:
  .long 0
  .word 0

.text
.globl switch_to_stack16
switch_to_stack16:
  movzwl %sp, %eax
  orl $0xa5c30000, %eax
  movl %eax, stack_target
  movw $0x6b, stack_target+4
  lssl stack_target, %esp
  ret

.globl switch_to_stack32
switch_to_stack32:
  movzwl %sp, %eax
  movl %eax, stack_target
  movw $0x3b, stack_target+4
  lssl stack_target, %esp
  ret
