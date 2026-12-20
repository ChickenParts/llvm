; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
section .start
global _start, foreign_entry, chain_entry
extern probe_main

_start:
    cli
    mov ax, 0x2000
    mov ss, ax
    mov sp, 0xff00
    push cs
    pop ds
    xor ax, ax
    mov es, ax
    mov word [es:0x180], int_entry
    mov ax, cs
    mov word [es:0x182], ax
    mov ax, 0x4000
    mov es, ax
    mov bx, 0x1357
    mov si, 0x2468
    mov di, 0x3579
    mov bp, 0x468a
    cld
.invoke:
%ifdef FAR_CODE
    push cs
%endif
    call probe_main
    test ax, ax
    jnz .exit
    mov ax, 7
    cmp sp, 0xff00
    jne .exit
    cmp bx, 0x1357
    jne .exit
    cmp si, 0x2468
    jne .exit
    cmp di, 0x3579
    jne .exit
    cmp bp, 0x468a
    jne .exit
    mov dx, ds
    cmp dx, 0x1000
    jne .exit
    pushf
    pop dx
    test dx, 0x400
    jnz .exit
    and dx, 0x200
    cmp dx, [cs:expected_if]
    jne .exit
    cmp word [cs:expected_if], 0
    jne .done
    ; Repeat with IF enabled, keeping hardware IRQs masked.
    mov word [cs:expected_if], 0x200
    mov al, 0xff
    out 0x21, al
    out 0xa1, al
    mov ax, 0x4000
    mov es, ax
    sti
    jmp .invoke
.done:
    xor ax, ax
.exit:
    cli
    out 0xf4, al
    hlt
    jmp .exit

expected_if: dw 0

foreign_entry:
    cmp ax, 0x1111
    jne .bad
    cmp bx, 0x2222
    jne .bad
    cmp cx, 0x3333
    jne .bad
    cmp dx, 0x4444
    jne .bad
    cmp si, 0x5555
    jne .bad
    cmp di, 0x6666
    jne .bad
    cmp bp, 0x7777
    jne .bad
    mov ax, ds
    cmp ax, 0x3000
    jne .bad
    mov ax, es
    cmp ax, 0x4000
    jne .bad
    mov ax, 0x1234
    mov ds, ax
    mov ax, 0x2345
    mov es, ax
    mov ax, 0xaaaa
    mov bx, 0xbbbb
    mov cx, 0xcccc
    mov dx, 0xdddd
    mov si, 0xeeee
    mov di, 0x9999
    mov bp, 0x8888
    stc
    std
    retf
.bad:
    mov ax, 0xbad0
    retf

int_entry:
    push bp
    mov bp, sp
    cmp word [ss:bp+8], 0xbeef
    jne .bad_stack
    or word [ss:bp+6], 0x0401
    pop bp
    push cs
    call foreign_entry
    iret
.bad_stack:
    pop bp
    mov ax, 0xbad1
    iret

chain_entry:
    push bp
    mov bp, sp
    pushf
    pop word [ss:bp-2]
    test word [ss:bp-2], 0x0200
    jnz .bad_flags
    test word [ss:bp-2], 1
    jz .bad_flags
    test word [ss:bp+6], 0x0200
    jz .bad_flags
    or word [ss:bp+6], 0x0401
    and word [ss:bp+6], 0xfdff
    pop bp
    push cs
    call foreign_entry
    iret
.bad_flags:
    and word [ss:bp+6], 0xfdff
    pop bp
    mov ax, 0xbad2
    iret
