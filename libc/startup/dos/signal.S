// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

.code32

// These cdecl helpers isolate the DPMI register ABI from the C implementation.
.text
.globl __llvm_libc_dos_dpmi_get_protected_vector
.type __llvm_libc_dos_dpmi_get_protected_vector,@function
__llvm_libc_dos_dpmi_get_protected_vector:
  pushl %ebx
  movl 8(%esp), %ebx
  movw $0x0204, %ax
  int $0x31
  jc 1f
  movl 12(%esp), %ebx
  movw %cx, (%ebx)
  movl 16(%esp), %ebx
  movl %edx, (%ebx)
  xorl %eax, %eax
  jmp 2f
1:
  movl $-1, %eax
2:
  popl %ebx
  ret
.size __llvm_libc_dos_dpmi_get_protected_vector, .-__llvm_libc_dos_dpmi_get_protected_vector

.globl __llvm_libc_dos_dpmi_set_protected_vector
.type __llvm_libc_dos_dpmi_set_protected_vector,@function
__llvm_libc_dos_dpmi_set_protected_vector:
  pushl %ebx
  movl 8(%esp), %ebx
  movl 12(%esp), %ecx
  movl 16(%esp), %edx
  movw $0x0205, %ax
  int $0x31
  jc 1f
  xorl %eax, %eax
  jmp 2f
1:
  movl $-1, %eax
2:
  popl %ebx
  ret
.size __llvm_libc_dos_dpmi_set_protected_vector, .-__llvm_libc_dos_dpmi_set_protected_vector

.globl __llvm_libc_dos_dpmi_get_segment_base
.type __llvm_libc_dos_dpmi_get_segment_base,@function
__llvm_libc_dos_dpmi_get_segment_base:
  pushl %ebx
  movl 8(%esp), %ebx
  movw $0x0006, %ax
  int $0x31
  jc 1f
  movzwl %cx, %eax
  shll $16, %eax
  movw %dx, %ax
  movl 12(%esp), %ebx
  movl %eax, (%ebx)
  xorl %eax, %eax
  jmp 2f
1:
  movl $-1, %eax
2:
  popl %ebx
  ret
.size __llvm_libc_dos_dpmi_get_segment_base, .-__llvm_libc_dos_dpmi_get_segment_base

.globl __llvm_libc_dos_dpmi_lock_linear_region
.type __llvm_libc_dos_dpmi_lock_linear_region,@function
__llvm_libc_dos_dpmi_lock_linear_region:
  pushl %ebx
  pushl %esi
  pushl %edi
  movl 16(%esp), %eax
  movw %ax, %cx
  shrl $16, %eax
  movw %ax, %bx
  movl 20(%esp), %eax
  movw %ax, %di
  shrl $16, %eax
  movw %ax, %si
  movw $0x0600, %ax
  int $0x31
  jc 1f
  xorl %eax, %eax
  jmp 2f
1:
  movl $-1, %eax
2:
  popl %edi
  popl %esi
  popl %ebx
  ret
.size __llvm_libc_dos_dpmi_lock_linear_region, .-__llvm_libc_dos_dpmi_lock_linear_region

.globl __llvm_libc_dos_dpmi_unlock_linear_region
.type __llvm_libc_dos_dpmi_unlock_linear_region,@function
__llvm_libc_dos_dpmi_unlock_linear_region:
  pushl %ebx
  pushl %esi
  pushl %edi
  movl 16(%esp), %eax
  movw %ax, %cx
  shrl $16, %eax
  movw %ax, %bx
  movl 20(%esp), %eax
  movw %ax, %di
  shrl $16, %eax
  movw %ax, %si
  movw $0x0601, %ax
  int $0x31
  jc 1f
  xorl %eax, %eax
  jmp 2f
1:
  movl $-1, %eax
2:
  popl %edi
  popl %esi
  popl %ebx
  ret
.size __llvm_libc_dos_dpmi_unlock_linear_region, .-__llvm_libc_dos_dpmi_unlock_linear_region

.globl __llvm_libc_dos_get_cs
.type __llvm_libc_dos_get_cs,@function
__llvm_libc_dos_get_cs:
  xorl %eax, %eax
  movw %cs, %ax
  ret
.size __llvm_libc_dos_get_cs, .-__llvm_libc_dos_get_cs

.globl __llvm_libc_dos_get_ds
.type __llvm_libc_dos_get_ds,@function
__llvm_libc_dos_get_ds:
  xorl %eax, %eax
  movw %ds, %ax
  ret
.size __llvm_libc_dos_get_ds, .-__llvm_libc_dos_get_ds

// INT 23h can arrive with a DOS-provided DS value. Read the application's data
// selector through readable CS, write the pending flag through DS, then restore
// the interrupted DS without calling C code.
.globl __llvm_libc_dos_int23_handler
.type __llvm_libc_dos_int23_handler,@function
__llvm_libc_dos_int23_handler:
  pushal
  pushw %ds
  pushw %es
  pushw %fs
  pushw %gs
  movw %cs:__llvm_libc_dos_signal_data_selector, %ax
  movw %ax, %ds
  movl $1, __llvm_libc_dos_pending_signal
  popw %gs
  popw %fs
  popw %es
  popw %ds
  popal
  iret
.globl __llvm_libc_dos_int23_handler_end
__llvm_libc_dos_int23_handler_end:
.size __llvm_libc_dos_int23_handler, .-__llvm_libc_dos_int23_handler

.section .note.GNU-stack,"",@progbits
