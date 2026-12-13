; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
section .text
global invoke_slots, prior
global seen, outer_flags, outer_segments, pool_seen, outer_words
invoke_slots:
    push bx
    push si
    push di
    push bp
    push ds
    push es
    mov ax,0x4567
    mov ds,ax
    mov ax,0x5678
    mov es,ax
    mov ax,0xa1a1
    mov bx,0xb2b2
    mov cx,0xc3c3
    mov dx,0xd4d4
    mov si,0x5151
    mov di,0x6161
    mov bp,0xb5b5
    std
    stc
    int 0x60
    int 0x62
    mov [cs:outer_words+0],ax
    mov [cs:outer_words+2],bx
    mov [cs:outer_words+4],cx
    mov [cs:outer_words+6],dx
    mov [cs:outer_words+8],si
    mov [cs:outer_words+10],di
    mov [cs:outer_words+12],bp
    pushf
    pop ax
    mov [cs:outer_flags],ax
    mov [cs:outer_segments],ds
    mov [cs:outer_segments+2],es
    cld
    pop es
    pop ds
    pop bp
    pop di
    pop si
    pop bx
    ret

prior:
    mov [cs:seen+0],ax
    mov [cs:seen+2],bx
    mov [cs:seen+4],cx
    mov [cs:seen+6],dx
    mov [cs:seen+8],si
    mov [cs:seen+10],di
    mov [cs:seen+12],bp
    mov [cs:seen+14],ds
    mov [cs:seen+16],es
    mov [cs:pool_seen],ss
    mov [cs:pool_seen+2],sp
    pushf
    pop ax
    mov [cs:seen+18],ax
    mov al,0x20
    out 0x20,al
    mov ax,0x0102
    mov ds,ax
    mov es,ax
    iret

section .data
seen: times 10 dw 0
pool_seen: times 2 dw 0
outer_words: times 7 dw 0
outer_flags: dw 0
outer_segments: times 2 dw 0
