// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
	.section .client.text,"ax",@progbits
	.globl far_handler_iret_continuation
	.type far_handler_iret_continuation,@function
far_handler_iret_continuation:
	# This is the exact LRETL destination. Capture state before a C prologue
	# or any register use changes the architectural return state.
	movl %esp, far_handler_iret_esp
	movl -8(%esp), %eax
	movl %eax, far_handler_iret_frame_eip
	movl -4(%esp), %eax
	movl %eax, far_handler_iret_frame_cs
	movl 0(%esp), %eax
	movl %eax, far_handler_iret_image+0
	movl 4(%esp), %eax
	movl %eax, far_handler_iret_image+4
	movl 8(%esp), %eax
	movl %eax, far_handler_iret_image+8
	movl 12(%esp), %eax
	movl %eax, far_handler_iret_image+12
	movl 16(%esp), %eax
	movl %eax, far_handler_iret_trailer
	movl $far_handler_guard_offset, %eax
	movl %ss:(%eax), %eax
	movl %eax, far_handler_iret_guard
	movl %ebx, far_handler_iret_ebx
	movl %esi, far_handler_iret_esi
	movl %edi, far_handler_iret_edi
	movl %ebp, far_handler_iret_ebp
	movw %cs, %ax
	movw %ax, far_handler_iret_cs
	movw %ds, %ax
	movw %ax, far_handler_iret_ds
	movw %es, %ax
	movw %ax, far_handler_iret_es
	movw %fs, %ax
	movw %ax, far_handler_iret_fs
	movw %gs, %ax
	movw %ax, far_handler_iret_gs
	movw %ss, %ax
	movw %ax, far_handler_iret_ss

	# Start a conventional client C stack, away from the consumed far frame.
	movl $far_handler_resume_stack_offset, %esp
	calll far_handler_iret_check
	calll client_entry
	ud2
	.size far_handler_iret_continuation, .-far_handler_iret_continuation

	.globl far_handler_lcall_probe
	.type far_handler_lcall_probe,@function
far_handler_lcall_probe:
	# Save the C caller's stack and callee-saved registers before switching to
	# a separate client SS region for a real immediate LCALL.
	movl %esp, far_handler_lcall_saved_esp
	movl %ebx, far_handler_lcall_saved_ebx
	movl %esi, far_handler_lcall_saved_esi
	movl %edi, far_handler_lcall_saved_edi
	movl %ebp, far_handler_lcall_saved_ebp
	movl $far_handler_lcall_stack_offset, %esp
	movl $0x11223344, 0(%esp)
	movl $0x55667788, 4(%esp)
	movl $0x99aabbcc, 8(%esp)
	movl $0xddeeff00, 12(%esp)
	movl $0x6a7b8c9d, 16(%esp)
	movl $0xb1b2b3b4, %ebx
	movl $0xe1e2e3e4, %esi
	movl $0xf1f2f3f4, %edi
	movl $0x13579bdf, %ebp

far_handler_lcall_site:
	lcalll $0x2b, $far_handler
	.globl far_handler_lcall_return
far_handler_lcall_return:
	movl %esp, far_handler_lcall_esp
	movl -8(%esp), %eax
	movl %eax, far_handler_lcall_frame_eip
	movl -4(%esp), %eax
	movl %eax, far_handler_lcall_frame_cs
	movl 0(%esp), %eax
	movl %eax, far_handler_lcall_image+0
	movl 4(%esp), %eax
	movl %eax, far_handler_lcall_image+4
	movl 8(%esp), %eax
	movl %eax, far_handler_lcall_image+8
	movl 12(%esp), %eax
	movl %eax, far_handler_lcall_image+12
	movl 16(%esp), %eax
	movl %eax, far_handler_lcall_trailer
	movl $far_handler_guard_offset, %eax
	movl %ss:(%eax), %eax
	movl %eax, far_handler_lcall_guard
	movl %ebx, far_handler_lcall_ebx
	movl %esi, far_handler_lcall_esi
	movl %edi, far_handler_lcall_edi
	movl %ebp, far_handler_lcall_ebp
	movw %cs, %ax
	movw %ax, far_handler_lcall_cs
	movw %ds, %ax
	movw %ax, far_handler_lcall_ds
	movw %es, %ax
	movw %ax, far_handler_lcall_es
	movw %fs, %ax
	movw %ax, far_handler_lcall_fs
	movw %gs, %ax
	movw %ax, far_handler_lcall_gs
	movw %ss, %ax
	movw %ax, far_handler_lcall_ss

	movl far_handler_lcall_saved_esp, %esp
	movl far_handler_lcall_saved_ebp, %ebp
	movl far_handler_lcall_saved_edi, %edi
	movl far_handler_lcall_saved_esi, %esi
	movl far_handler_lcall_saved_ebx, %ebx
	retl
	.size far_handler_lcall_probe, .-far_handler_lcall_probe

	.section .client.data,"aw",@progbits
	.align 4
	.globl far_handler_lcall_saved_esp
far_handler_lcall_saved_esp:
	.long 0
	.globl far_handler_lcall_saved_ebp
far_handler_lcall_saved_ebp:
	.long 0
	.globl far_handler_lcall_saved_edi
far_handler_lcall_saved_edi:
	.long 0
	.globl far_handler_lcall_saved_esi
far_handler_lcall_saved_esi:
	.long 0
	.globl far_handler_lcall_saved_ebx
far_handler_lcall_saved_ebx:
	.long 0
