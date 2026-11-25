/* Test-only DOS entry shim for controlling the environment pathname trailer. */
	.arch i8086
	.code16

#ifndef IA16_TEST_PATH_VISIBLE_BYTES
# error IA16_TEST_PATH_VISIBLE_BYTES must be provided by the fixture
#endif

	.section .startupA,"ax",@progbits
	.global __ia16_startup_path_boundary_entry
	.type __ia16_startup_path_boundary_entry,@function
	.extern _start
	.extern ia16_startup_bss_probe
	.extern __ia16_startup_stack_floor
__ia16_startup_path_boundary_entry:
	/* DOS enters with the PSP available through INT 21h/AH=62h. */
	movw	$0x00e9, %dx
	movb	$'E', %al
	outb	%al, %dx
	movb	$0x62, %ah
	int	$0x21
	movw	%bx, %cs:.Lpsp_segment
	movw	%bx, %es
	movw	%es:0x2c, %si
	testw	%si, %si
	jz	.Lfixture_failure
	movw	%si, %cs:.Lsource_environment_segment

	/* Free 8KB at the high end of this process for a guarded environment. */
	movw	%cs:.Lpsp_segment, %ax
	decw	%ax
	movw	%ax, %es
	movw	%es:3, %cx
	cmpw	$0x220, %cx
	jbe	.Lallocate_environment
	subw	$0x200, %cx
	movw	%cx, %bx
	movw	%cs:.Lpsp_segment, %ax
	movw	%ax, %es
	movb	$0x4a, %ah
	int	$0x21
	jc	.Lfixture_failure

.Lallocate_environment:
	/* 0x120 paragraphs hold 4096 environment bytes, 261 path bytes, guards. */
	movw	$0x120, %bx
	movb	$0x48, %ah
	int	$0x21
	jc	.Lfixture_failure
	movw	%ax, %cs:.Ltarget_environment_segment

	/* Preserve the maximal environment exactly, then replace only its trailer. */
	movw	%cs:.Lsource_environment_segment, %ax
	movw	%ax, %ds
	movw	%cs:.Ltarget_environment_segment, %ax
	movw	%ax, %es
	xorw	%si, %si
	xorw	%di, %di
	movw	$4096, %cx
	rep	movsb
	movb	$'T', %al
	movw	$0x00e9, %dx
	outb	%al, %dx
	movw	$1, %ax
	stosw
	movb	$'P', %al
	movw	$IA16_TEST_PATH_VISIBLE_BYTES, %cx
	rep	stosb
	xorb	%al, %al
	stosb

	/* The fixed guard follows the largest (261-byte) one-past string. */
	movw	$4359, %di
	movb	$0xa5, %al
	stosb
	movw	$0x5aa5, %ax
	stosw

	/* Point the PSP at the controlled block and report its segment to the parent. */
	movw	%cs:.Lpsp_segment, %ax
	movw	%ax, %es
	movw	%cs:.Ltarget_environment_segment, %dx
	movw	%dx, %es:0x2c
	movw	%es:0x16, %ax
	movw	%ax, %es
	movw	%cs:.Lpsp_segment, %ax
	movw	%ax, %es:0x80
	movw	%dx, %es:0x82
	movw	%cs:.Lpsp_segment, %ax
	movw	%ax, %ds
	movw	%ss, %ax
	movw	%ax, %es
	movb	$0xa5, %es:ia16_startup_bss_probe
	movw	$__ia16_startup_stack_floor, %di
	movw	$0x5aa5, %ax
	movw	%ax, %es:(%di)
	movw	$0x00e9, %dx
	movb	$'J', %al
	outb	%al, %dx
	jmp	_start

.Lfixture_failure:
	movw	$0x00e9, %dx
	movb	$'F', %al
	outb	%al, %dx
	movb	$0x7e, %al
	movb	$0x4c, %ah
	int	$0x21
	hlt
	jmp	.
	.size __ia16_startup_path_boundary_entry, .-__ia16_startup_path_boundary_entry

.Lpsp_segment:
	.word 0
.Lsource_environment_segment:
	.word 0
.Ltarget_environment_segment:
	.word 0
