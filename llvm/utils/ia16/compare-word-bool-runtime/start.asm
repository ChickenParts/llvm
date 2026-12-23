; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
section .start
global _start
extern ult32, uge32, ugt32, ule32, ne32, eq32, ne16, eq16, live32

_start:
 cli
 cld
 mov ax,cs
 mov ds,ax
 mov es,ax
 mov ax,0x2000
 mov ss,ax
 mov sp,0xff00
 xor si,si
.outer:
 xor di,di
.inner:
 ; Independent unsigned reference: high word first, then low word.
 mov bp,1
 mov ax,[cs:values+si+2]
 cmp ax,[cs:values+di+2]
 jb .compare32_done
 ja .greater32
 mov ax,[cs:values+si]
 cmp ax,[cs:values+di]
 jb .compare32_done
 ja .greater32
 mov bp,2
 jmp .compare32_done
.greater32:
 mov bp,4
.compare32_done:
%macro CHECK_RESULT 1
 xor dx,dx
 test bp,%1
 jz %%zero
 inc dx
%%zero:
 cmp ax,dx
 je $+5
 jmp near fail
 cmp sp,0xff00
 je $+5
 jmp near fail
%endmacro
%macro PUSH_ARGS32 0
 push word [cs:values+di+2]
 push word [cs:values+di]
 push word [cs:values+si+2]
 push word [cs:values+si]
%endmacro
%macro CHECK32 2
 PUSH_ARGS32
 call %1
 add sp,8
 CHECK_RESULT %2
%endmacro
 CHECK32 ult32,1
 CHECK32 uge32,6
 CHECK32 ugt32,4
 CHECK32 ule32,3
 CHECK32 ne32,5
 CHECK32 eq32,2

 mov word [cs:boolslot],0x9876
 mov ax,boolslot
 push ax
 PUSH_ARGS32
 call live32
 add sp,10
 test bp,1
 jz .other
 cmp ax,[cs:values+si]
 je $+5
 jmp near fail
 cmp dx,[cs:values+si+2]
 je $+5
 jmp near fail
 cmp word [cs:boolslot],1
 je $+5
 jmp near fail
 jmp .live_done
.other:
 cmp ax,[cs:values+di]
 je $+5
 jmp near fail
 cmp dx,[cs:values+di+2]
 je $+5
 jmp near fail
 cmp word [cs:boolslot],0
 je $+5
 jmp near fail
.live_done:
 cmp sp,0xff00
 je $+5
 jmp near fail
 ; Separately check equality of the low words, including nonzero differences.
 mov bp,2
 mov ax,[cs:values+si]
 cmp ax,[cs:values+di]
 je .equal16
 mov bp,5
.equal16:
%macro CHECK16 2
 push word [cs:values+di]
 push word [cs:values+si]
 call %1
 add sp,4
 CHECK_RESULT %2
%endmacro
 CHECK16 ne16,5
 CHECK16 eq16,2
 add di,4
 cmp di,values_end-values
 jae .next_outer
 jmp near .inner
.next_outer:
 add si,4
 cmp si,values_end-values
 jae .done
 jmp near .outer
.done:
 mov al,0x10
 out 0xf4,al
 hlt
fail:
 mov al,0x20
 out 0xf4,al
 hlt

values: dd 0,1,0xff,0x100,0x7fff,0x8000,0xffff,0x10000,0x10001,0x7fffffff,0x80000000,0xffffffff
values_end:
boolslot: dw 0
