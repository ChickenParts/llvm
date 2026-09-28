; Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

bits 16
cpu 386
section .start
global _start
extern below20, beloweq20, at_least20
_start:
 cli
 cld
 mov ax,0x2000
 mov ss,ax
 mov sp,0xff00
 mov ax,0x3000
 mov ds,ax
 mov ax,0x4000
 mov es,ax
%macro CHECK 3
 mov dword [ss:0xfff8],0x11223344
 mov dword [ss:0],0x55667788
 mov dword [ss:0xfffc],%1
 mov eax,0xa1a10000
 mov ebx,0xb2b20000
 mov ecx,0xc3c30000
 mov edx,0xd4d40000
 mov esi,0xe5e50000
 mov edi,0xf6f60000
 mov ebp,0xa7a70000
 push word 0xfffc
 call %2
 add sp,2
 cmp ax,%3
 jne fail
 shr eax,16
 cmp ax,0xa1a1
 jne fail
 shr ebx,16
 cmp bx,0xb2b2
 jne fail
 shr ecx,16
 cmp cx,0xc3c3
 jne fail
 shr edx,16
 cmp dx,0xd4d4
 jne fail
 shr esi,16
 cmp si,0xe5e5
 jne fail
 shr edi,16
 cmp di,0xf6f6
 jne fail
 shr ebp,16
 cmp bp,0xa7a7
 jne fail
 cmp sp,0xff00
 jne fail
 mov ax,ds
 cmp ax,0x3000
 jne fail
 mov ax,es
 cmp ax,0x4000
 jne fail
 mov ax,ss
 cmp ax,0x2000
 jne fail
 cmp dword [ss:0xfff8],0x11223344
 jne fail
 cmp dword [ss:0],0x55667788
 jne fail
 cmp dword [ss:0xfffc],%1
 jne fail
%endmacro
%macro VALUE 1
 CHECK %1,below20,(%1 < 20)
 CHECK %1,beloweq20,(%1 <= 20)
 CHECK %1,at_least20,(%1 >= 20)
%endmacro
 VALUE 0
 VALUE 19
 VALUE 20
 VALUE 21
 VALUE 0xffff
 VALUE 0x10000
 VALUE 0xffffffff
 mov al,0x10
 out 0xf4,al
 hlt
fail:
 mov al,0x20
 out 0xf4,al
 hlt
