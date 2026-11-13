        .section .text,"ax",@progbits
        .globl _start
_start:
        movw    %cs, %ax
        movw    %ax, %ds
        movw    $0x00e9, %dx
        movw    $child_message, %si
.Lprint:
        lodsb
        testb   %al, %al
        jz      .Lexit
        outb    %al, %dx
        jmp     .Lprint
.Lexit:
        movw    $0x4c00, %ax
        int     $0x21

child_message:
        .asciz  "CHILD-EXECUTED\r\n"
