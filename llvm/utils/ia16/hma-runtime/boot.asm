bits 16
cpu 8086
org 0x7c00
%ifndef TAIL
%define TAIL 0
%endif
    jmp 0x0000:start
start:
    cli
    xor ax, ax
    mov ds, ax
    mov ss, ax
    mov sp, 0x7c00
    sti
    mov ax, 0x1000
    mov es, ax
    xor bx, bx
    mov ax, 0x0211
    mov cx, 0x0002
    xor dh, dh
    int 0x13
    jc fail
    cli
    in al, 0x92
    or al, 2
    out 0x92, al
    mov ax, 0x2000
    mov es, ax
    xor di, di
    xor ax, ax
    mov cx, 0x4000
    cld
    rep stosb
    mov ax, 0x1000
    mov ds, ax
    mov si, 0x2000
    mov di, 0x2000
    mov cx, 512
    rep movsb
    ; A huge pointer to 221f:0000 aliases 2200:01f0. The probe must
    ; preserve that address when converting it to a CS-relative pointer.
    mov ax, 0x221f
    push ax
    xor ax, ax
    push ax
    call 0x2200:0x0100
    add sp, 4
    cmp ax, 0x1357
    jne fail
    xor si, si
    mov ax, 0xffff
    mov es, ax
    mov di, 0x10
    mov cx, 0x2000
    rep movsb
    xor ax, ax
    mov ds, ax
    mov ax, 0x2000
    mov es, ax
    mov word [es:0x2014], TAIL
    mov word [es:0x2018], old_vector
    mov word [es:0x201a], 0
    mov ax, [es:0x2000]
    mov [0x180], ax
    mov ax, [es:0x2002]
    cmp ax, 0xffff
    jne fail
    mov [0x182], ax
    mov ax, [es:0x2004]
    mov [0x184], ax
    mov ax, [es:0x2006]
    cmp ax, 0xffff
    jne fail
    mov [0x186], ax
    mov ax, 0x3000
    mov ss, ax
    mov sp, 0x1000
    mov ax, 0x4000
    mov ds, ax
    mov ax, 0x5000
    mov es, ax
    std
    int 0x60
    pushf
    pop ax
    test ax, 0x400
    jz fail
    cld
    mov al, 'I'
    out 0xe9, al
    mov ax, ds
    cmp ax, 0x4000
    jne fail
    mov ax, ss
    cmp ax, 0x3000
    jne fail
    cmp sp, 0x1000
    jne fail
    mov al, 'R'
    out 0xe9, al
    mov ax, 0x2000
    mov es, ax
    cmp word [es:0x2010], 0x5aa5
    jne fail
    mov al, 'D'
    out 0xe9, al
    push cs
    mov ax, .callback_return
    push ax
    xor ax, ax
    mov es, ax
    push word [es:0x186]
    push word [es:0x184]
    mov ax, 0x5000
    mov es, ax
    sti
    std
    retf
.callback_return:
    pushf
    pop ax
    and ax, 0x600
    cmp ax, 0x200
    jne fail
    cli
    mov al, 'C'
    out 0xe9, al
    mov ax, ds
    cmp ax, 0x4000
    jne fail
    mov ax, ss
    cmp ax, 0x3000
    jne fail
    cmp sp, 0x1000
    jne fail
    mov ax, 0x2000
    mov es, ax
    cmp word [es:0x2010], 0xcafe
    jne fail
    mov al, 'P'
    out 0xe9, al
    mov al, 0x10
    out 0xf4, al
    jmp halt
old_vector:
    push ax
    pushf
    pop ax
    and ax, 0x700
    cmp ax, 0x400
    jne fail
    pop ax
    iret
fail:
    mov al, 'F'
    out 0xe9, al
    mov ax, 0x2000
    mov es, ax
    mov al, [es:0x201c]
    add al, '0'
    out 0xe9, al
    mov al, 0x11
    out 0xf4, al
    cli
halt: hlt
    jmp halt
times 510-($-$$) db 0
dw 0xaa55
