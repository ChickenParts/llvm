/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
.code16
.section .data
.align 4
_stack_switch_target:
  .long 0
  .word 0

.section .text
.globl switch_to_stack16
switch_to_stack16:
  movl %esp, %eax
  andl $0xffff, %eax
  orl $0xa5c30000, %eax
  movl %eax, _stack_switch_target
  movw $0x6b, _stack_switch_target+4
  lssl _stack_switch_target, %esp
  ret

.globl switch_to_stack32
switch_to_stack32:
  movl %esp, %eax
  andl $0xffff, %eax
  movl %eax, _stack_switch_target
  movw $0x3b, _stack_switch_target+4
  lssl _stack_switch_target, %esp
  ret

.globl trigger_nonpresent_ds
trigger_nonpresent_ds:
  movw $0x60, %ax
  movw %ax, %ds
  ret
