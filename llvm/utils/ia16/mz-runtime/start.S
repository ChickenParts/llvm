        .section .text.startup,"ax",@progbits
        .globl _start
        .extern __DGROUP__
        .extern __stack_end
        .extern mz_bss_probe
        .extern mz_payload
        .space  0x28, 0x90
_start:
        /* DOS enters with DS=ES=PSP. Save ES before explicitly selecting DGROUP. */
        movw    %es, %bx
        movw    $__DGROUP__@SEG16, %ax
        cmpw    %bx, %ax
        je      .Lbad_dgroup
        movw    %ax, %ds
        movw    %ax, %es
        cld

        /* This image deliberately uses distinct code and data segments. */
        movw    %cs, %dx
        movw    %ds, %ax
        cmpw    %ax, %dx
        je      .Lbad_segments
        movw    %ss, %dx
        movw    %ds, %ax
        cmpw    %ax, %dx
        jne     .Lbad_stack_segment
        movw    %sp, %dx
        cmpw    $__stack_end, %dx
        jne     .Lbad_stack_pointer

        /* C observes a zero-initialized BSS even though DOS does not provide it. */
        movw    $mz_bss_probe, %di
        movw    $256, %cx
        xorw    %ax, %ax
        rep     stosb

        callw   mz_payload
        movb    $0x4c, %ah
        int     $0x21

.Lbad_dgroup:
        movb    $0x22, %al
        jmp     .Lexit
.Lbad_segments:
        movb    $0x23, %al
        jmp     .Lexit
.Lbad_stack_segment:
        movb    $0x24, %al
        jmp     .Lexit
.Lbad_stack_pointer:
        movb    $0x25, %al
.Lexit:
        movb    $0x4c, %ah
        int     $0x21
