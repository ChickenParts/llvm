# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
	.section .client.text,"ax",@progbits
	.globl far_return_probe
	.type far_return_probe,@function
far_return_probe:
	pushfl
	pushl %ebp
	pushl %edi
	pushl %esi
	pushl %ebx

	# The argument is now 24 bytes above ESP after the saved flags and GPRs.
	movl 24(%esp), %eax
	movl %eax, far_return_operation

	movl $0xa0a0b000, %eax
	movb far_return_operation, %al
	movl $0xb1b2b3b4, %ebx
	movl $0xc1c2c3c4, %ecx
	movl $0xd1d2d3d4, %edx
	movl $0xe1e2e3e4, %esi
	movl $0xf1f2f3f4, %edi
	movl $0x13579bdf, %ebp
	movl %esp, far_return_esp_before

	# CPL3/IOPL0 can change arithmetic flags and DF, but IF/IOPL stay zero.
	pushl $0x00000457
	popfl

far_return_call_site:
	lcalll $0x2b, $state_noop
far_return_after_call:
	movl $0x39500000, far_return_marker
	pushfl
	popl far_return_eflags
	movl %esp, far_return_esp_after
	movl %eax, far_return_eax
	movl %ebx, far_return_ebx
	movl %ecx, far_return_ecx
	movl %edx, far_return_edx
	movl %esi, far_return_esi
	movl %edi, far_return_edi
	movl %ebp, far_return_ebp

	movw %cs, %ax
	movw %ax, far_return_cs
	movw %ds, %ax
	movw %ax, far_return_ds
	movw %es, %ax
	movw %ax, far_return_es
	movw %fs, %ax
	movw %ax, far_return_fs
	movw %gs, %ax
	movw %ax, far_return_gs
	movw %ss, %ax
	movw %ax, far_return_ss

	popl %ebx
	popl %esi
	popl %edi
	popl %ebp
	popfl
	retl
	.size far_return_probe, .-far_return_probe
