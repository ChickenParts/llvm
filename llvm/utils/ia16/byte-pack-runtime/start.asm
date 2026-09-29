; Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

bits 16
cpu 386
section .start
global _start
extern test_main

_start:
 cli
 cld
 mov ax,0x2000
 mov ss,ax
 mov sp,0xff00
 mov ax,0x1000
 mov ds,ax
 mov ax,0x4000
 mov es,ax
 call test_main
 or ax,ax
 jnz fail
 mov al,0x10
 out 0xf4,al
 hlt
fail:
 mov al,0x20
 out 0xf4,al
 hlt

global pack_bytes_dirty
extern pack_bytes
pack_bytes_dirty:
 push bp
 mov bp,sp
 push bx
 push si
 push di
 ; Put the low argument word first so the first C argument is at BP+4.
 push word [bp+6]
 push word [bp+4]
 ; Vary unrelated caller registers and make the undefined argument padding
 ; conspicuous. The byte parameters occupy the low byte of each word slot.
 mov ax,[bp+4]
 mov bx,[bp+6]
 mov cx,0xc3c3
 xor cx,ax
 xor cx,bx
 mov dx,0xd4d4
 mov si,0xe5e5
 mov di,0xf6f6
 call pack_bytes
 add sp,4
 push ax
 pop cx
 pop di
 pop si
 pop bx
 mov ax,cx
 mov sp,bp
 pop bp
 ret
