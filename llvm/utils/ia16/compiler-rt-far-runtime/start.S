	.section .text.startup,"ax",@progbits
	.globl _start
	.extern __DGROUP__
	.extern __stack_end
	.extern runtime_bss_probe
	.extern mz_core_payload
	.space 0x28, 0x90
_start:
	cli
	movw	$__DGROUP__@SEG16, %ax
	movw	%ax, %ds
	movw	%ax, %es
	movw	%ax, %ss
	movw	$__stack_end, %sp
	sti
	cld

	movw	%cs, %dx
	movw	%ds, %ax
	cmpw	%ax, %dx
	je	.Lbad_segments
	movw	%ss, %dx
	cmpw	%ax, %dx
	jne	.Lbad_segments
	movw	%sp, %dx
	cmpw	$__stack_end, %dx
	jne	.Lbad_stack

	movw	$runtime_bss_probe, %di
	movw	$2, %cx
	xorw	%ax, %ax
	rep	stosb

	movw	$0x1357, %bx
	movw	$0x2468, %si
	movw	$0x369a, %di
	movw	$0x4bcd, %bp
	callw	mz_core_payload
	cmpw	$0x1357, %bx
	jne	.Lbad_registers
	cmpw	$0x2468, %si
	jne	.Lbad_registers
	cmpw	$0x369a, %di
	jne	.Lbad_registers
	cmpw	$0x4bcd, %bp
	jne	.Lbad_registers
	movw	%ds, %cx
	movw	%ss, %dx
	cmpw	%cx, %dx
	jne	.Lbad_segments
	movw	%es, %dx
	cmpw	%cx, %dx
	jne	.Lbad_segments
	movw	%sp, %dx
	cmpw	$__stack_end, %dx
	jne	.Lbad_stack
	testw	%ax, %ax
	jne	.Lbad_payload

	xorw	%ax, %ax
	jmp	.Lexit
.Lbad_segments:
	movb	$0x41, %al
	jmp	.Lexit
.Lbad_stack:
	movb	$0x42, %al
	jmp	.Lexit
.Lbad_registers:
	movb	$0x43, %al
	jmp	.Lexit
.Lbad_payload:
	movb	$0x44, %al
.Lexit:
	movb	$0x4c, %ah
	int	$0x21
