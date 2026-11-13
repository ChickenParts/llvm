        .section .text,"ax",@progbits
        .globl _start
_start:
        /* DOS starts an MZ image with DS pointing at its PSP. */
        movw    %ds, %bp
        movw    %cs, %ax
        movw    %ax, %ds
        movw    %ax, %es

        /* EXEC's parameter block points to the command tail and PSP FCBs. */
        movw    $command_tail, exec_parameters + 2
        movw    %cs, exec_parameters + 4
        movw    %bp, exec_parameters + 8
        movw    %bp, exec_parameters + 12
        movw    $child_name, %dx
        movw    $exec_parameters, %bx
        movw    $0x4b00, %ax
        int     $0x21
        jc      .Lexec_failed

        movb    $0x4d, %ah
        int     $0x21
        testw   %ax, %ax
        jnz     .Lchild_failed

        movw    $pass_message, %si
        call    print_message
        xorb    %al, %al
        jmp     exit_dos

.Lexec_failed:
        cmpw    $8, %ax                 /* DOS error 8 means insufficient memory. */
        jne     .Lexec_other
        movw    $exec_nomem_message, %si
        call    print_message
        movb    $8, %al
        jmp     exit_dos

.Lexec_other:
        movw    $exec_other_message, %si
        call    print_message
        movb    $13, %al
        jmp     exit_dos

.Lchild_failed:
        movw    $child_failed_message, %si
        call    print_message
        movb    $1, %al

exit_dos:
        movb    $0x4c, %ah
        int     $0x21
        hlt
        jmp     exit_dos

print_message:
        lodsb
        testb   %al, %al
        jz      .Lprint_done
        movw    $0x00e9, %dx
        outb    %al, %dx
        jmp     print_message
.Lprint_done:
        ret

        .balign 2
child_name:
        .asciz  "MZCHILD.EXE"
command_tail:
        .byte   0, 0x0d
pass_message:
        .asciz  "PARENT-EXEC-PASS\r\n"
exec_nomem_message:
        .asciz  "PARENT-EXEC-NOMEM\r\n"
exec_other_message:
        .asciz  "PARENT-EXEC-OTHER\r\n"
child_failed_message:
        .asciz  "PARENT-CHILD-FAIL\r\n"
exec_parameters:
        .word   0                       /* Inherit the environment. */
        .word   0, 0                    /* Command tail offset:segment. */
        .word   0x005c, 0               /* PSP FCB 1 offset:segment. */
        .word   0x006c, 0               /* PSP FCB 2 offset:segment. */
