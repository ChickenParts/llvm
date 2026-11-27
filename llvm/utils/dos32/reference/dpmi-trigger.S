/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
	.code32
	.text
	.globl _dos32dpmi_trigger_protected_interrupt
_dos32dpmi_trigger_protected_interrupt:
	int $0x60
	ret

	.globl _dos32dpmi_breakpoint_exception_handler
_dos32dpmi_breakpoint_exception_handler:
	pushal
	pushfl
	pushw %ds
	/* Read through the flat code selector before loading the client DS. */
	movw %cs:_ProcessorExceptionDataSelector, %ax
	movw %ax, %ds
	incl _ProcessorExceptionCount
	popw %ds
	popfl
	popal
	/* DPMI 0.9 returns to the host through its far return frame. */
	lretl
