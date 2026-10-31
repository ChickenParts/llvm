; Explicit completion for 86Box's unit-test device, using only 8086 opcodes.
bits 16
org 0x100
%ifndef TEST_EXIT_CODE
%define TEST_EXIT_CODE 0
%endif
    mov al, '8'
    out 0x80, al
    mov al, '6'
    out 0x80, al
    mov al, 'B'
    out 0x80, al
    mov al, 'o'
    out 0x80, al
    mov al, 'x'
    out 0x80, al
    xor ax, ax
    out 0x80, al             ; unit-test device base = 0x0100
    inc ax
    out 0x80, al
    mov dx, 0x100
    mov al, 4                ; exit command
    out dx, al
    inc dx
    mov al, TEST_EXIT_CODE
    out dx, al
    cli
    hlt
    jmp $-1
