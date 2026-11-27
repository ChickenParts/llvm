; Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
section .text
global _start, far_target, fixture_error
extern probe_main
_start:
 cli
 mov ax,cs
 mov ss,ax
 mov sp,0xff00
 mov ds,ax
 mov es,ax
 xor ax,ax
 mov es,ax
 mov word [es:0x180],int_target
 mov word [es:0x182],cs
 mov ax,cs
 mov es,ax
 mov word [cs:fixture_error],0
 mov bx,0xb1b1
 mov si,0x5151
 mov di,0xd1d1
 mov bp,0xb2b2
 call probe_main
 test ax,ax
 jnz fail
 cmp bx,0xb1b1
 jne fail
 cmp si,0x5151
 jne fail
 cmp di,0xd1d1
 jne fail
 cmp bp,0xb2b2
 jne fail
 cmp sp,0xff00
 jne fail
 mov ax,ds
 mov dx,cs
 cmp ax,dx
 jne fail
 mov ax,es
 cmp ax,dx
 jne fail
 mov ax,ss
 cmp ax,dx
 jne fail
 pushf
 pop ax
 test ax,0x0600
 jnz fail
 mov al,0x10
 out 0xf4,al
 hlt
fail:
 mov al,0x20
 out 0xf4,al
 hlt

; These handlers save the entry image before their tests use registers/FLAGS.
%macro SNAPSHOT 0
 mov [cs:entry_ax],ax
 mov [cs:entry_bx],bx
 mov [cs:entry_cx],cx
 mov [cs:entry_dx],dx
 mov [cs:entry_si],si
 mov [cs:entry_di],di
 mov [cs:entry_bp],bp
 mov [cs:entry_ds],ds
 mov [cs:entry_es],es
%endmacro
%macro CHECK_INPUT 0
 cmp word [cs:entry_ax],0x1111
 jne bad_input
 cmp word [cs:entry_bx],0x2222
 jne bad_input
 cmp word [cs:entry_cx],0x3333
 jne bad_input
 cmp word [cs:entry_dx],0x4444
 jne bad_input
 cmp word [cs:entry_si],0x5555
 jne bad_input
 cmp word [cs:entry_di],0x6666
 jne bad_input
 cmp word [cs:entry_bp],0x7777
 jne bad_input
 cmp word [cs:entry_ds],0x1234
 jne bad_input
 cmp word [cs:entry_es],0x5678
 jne bad_input
%endmacro
%macro OUTPUT_REGS 0
 mov ax,0xa123
 mov ds,ax
 mov ax,0xa567
 mov es,ax
 mov bx,0xa222
 mov cx,0xa333
 mov dx,0xa444
 mov si,0xa555
 mov di,0xa666
 mov bp,0xa777
 mov ax,0xa111
%endmacro
far_target:
 SNAPSHOT
 CHECK_INPUT
 OUTPUT_REGS
 std
 stc
 retf
int_target:
 SNAPSHOT
 mov bp,sp
%ifdef NEGATIVE_CONTROL
 cmp word [ss:bp+6],0xbeee
%else
 cmp word [ss:bp+6],0xbeef
%endif
 jne bad_input
 or word [ss:bp+4],0x0401
 CHECK_INPUT
 OUTPUT_REGS
 iret
bad_input:
 mov word [cs:fixture_error],1
 mov al,0x21
 out 0xf4,al
 hlt
fixture_error: dw 0
entry_ax: dw 0
entry_bx: dw 0
entry_cx: dw 0
entry_dx: dw 0
entry_si: dw 0
entry_di: dw 0
entry_bp: dw 0
entry_ds: dw 0
entry_es: dw 0
