// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
.code32
.text

.globl __dos32_callback_allocate
.type __dos32_callback_allocate,@function
__dos32_callback_allocate:
  pushl %ebp
  movl %esp, %ebp
  pushl %ebx
  pushl %esi
  pushl %edi
  pushw %ds
  pushw %es
  movw %ds, %ax
  movw %ax, %es
  movw %cs, %ax
  movw %ax, %ds
  movl $__dos32_callback_entry, %esi
  movl 8(%ebp), %edi
  movl $0x0303, %eax
  int $0x31
  jc 1f
  movl 12(%ebp), %ebx
  movw %cx, %es:(%ebx)
  movl 16(%ebp), %ebx
  movw %dx, %es:(%ebx)
  xorl %eax, %eax
  jmp 2f
1:
  movl $-1, %eax
2:
  popw %es
  popw %ds
  popl %edi
  popl %esi
  popl %ebx
  popl %ebp
  ret
.size __dos32_callback_allocate, .-__dos32_callback_allocate

.globl __dos32_callback_free
.type __dos32_callback_free,@function
__dos32_callback_free:
  movl 4(%esp), %ecx
  movl 8(%esp), %edx
  movl $0x0304, %eax
  int $0x31
  jc 1f
  xorl %eax, %eax
  ret
1:
  movl $-1, %eax
  ret
.size __dos32_callback_free, .-__dos32_callback_free

.globl __dos32_vif_disable
.type __dos32_vif_disable,@function
__dos32_vif_disable:
  movl $0x0900, %eax
  int $0x31
  movzbl %al, %eax
  ret
.size __dos32_vif_disable, .-__dos32_vif_disable

.globl __dos32_vif_restore
.type __dos32_vif_restore,@function
__dos32_vif_restore:
  movl 4(%esp), %eax
  orl $0x0900, %eax
  int $0x31
  ret
.size __dos32_vif_restore, .-__dos32_vif_restore

// DPMI 0303 enters with a locked host stack, DS:ESI pointing to the real-mode
// return stack, and ES:EDI pointing to the supplied real-mode register frame.
// The callback models RETF, switches to a locked flat stack for ordinary C,
// and returns to the host with its original ES:EDI and an IRETD.
.globl __dos32_callback_entry
.type __dos32_callback_entry,@function
__dos32_callback_entry:
  pushal
  pushw %ds
  pushw %es
  pushw %fs
  pushw %gs
  movw (%esi), %ax
  movw %ax, %es:42(%edi)
  addw $2, %si
  movw (%esi), %ax
  movw %ax, %es:44(%edi)
  addw $4, %es:46(%edi)
  movw %cs:__dos32_callback_ds, %ax
  movw %ax, %ds
  movw %ss, %ax
  movw %ax, __dos32_callback_old_ss
  movl %esp, __dos32_callback_old_esp
  movw %ds, %ax
  movw %ax, %es
  movw %ax, %ss
  movl $__dos32_callback_stack+8208, %esp
  andl $-16, %esp
  cld
  subl $8, %esp
  pushl __dos32_callback_context
  pushl $__dos32_callback_frame
  call *__dos32_callback_handler
  cmpl $0xa5a5a5a5, __dos32_callback_stack
  jne 3f
  cmpl $0xa5a5a5a5, __dos32_callback_stack+4
  jne 3f
  cmpl $0xa5a5a5a5, __dos32_callback_stack+8
  jne 3f
  cmpl $0xa5a5a5a5, __dos32_callback_stack+12
  jne 3f
  cmpl $0x5a5a5a5a, __dos32_callback_stack+8208
  jne 3f
  cmpl $0x5a5a5a5a, __dos32_callback_stack+8212
  jne 3f
  cmpl $0x5a5a5a5a, __dos32_callback_stack+8216
  jne 3f
  cmpl $0x5a5a5a5a, __dos32_callback_stack+8220
  je 4f
3:
  movl $1, __dos32_callback_stack_fault
4:
  movw __dos32_callback_old_ss, %ax
  movl __dos32_callback_old_esp, %edx
  movw %ax, %ss
  movl %edx, %esp
  popw %gs
  popw %fs
  popw %es
  popw %ds
  popal
  iretl
.globl __dos32_callback_entry_end
__dos32_callback_entry_end:
.size __dos32_callback_entry, .-__dos32_callback_entry
.section .note.GNU-stack,"",@progbits
