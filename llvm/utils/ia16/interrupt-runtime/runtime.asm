bits 16
cpu 8086
%ifdef CONTEXT_MODE
%define EXPECT_AX 0xa123
%define EXPECT_BX 0xb234
%define EXPECT_DS 0x5000
%define EXPECT_ES 0x6000
%else
%define EXPECT_AX 0x1122
%define EXPECT_BX 0x3344
%define EXPECT_DS 0x3000
%define EXPECT_ES 0x4000
%endif
section .start
global _start
extern handler
_start:
 cli
 mov ax,0x2000
 mov ss,ax
 mov sp,0xff00
 xor ax,ax
 mov es,ax
 mov word [es:0x180],handler
 mov word [es:0x182],cs
 mov word [ss:0xff00],0x5aa5
 mov word [ss:0xfe00],0xa55a
 mov byte [cs:phase],0
again:
 mov ax,0x3000
 mov ds,ax
 mov ax,0x4000
 mov es,ax
 mov ax,0x1122
 mov bx,0x3344
 mov cx,0x5566
 mov dx,0x7788
 mov si,0x99aa
 mov di,0xbbcc
 mov bp,0xddee
 ; Fixed arithmetic flags, DF=1, IF=0. Second invocation starts CF=1.
 cmp byte [cs:phase],0
 jne carry_input
 push word [cs:flags_clear]
 jmp flags_ready
carry_input:
 push word [cs:flags_set]
flags_ready:
 popf
 int 0x60
 pushf
 pop word [cs:returned_flags]
 cmp ax,EXPECT_AX
 jne fail_regs
 cmp bx,EXPECT_BX
 jne fail_regs
 cmp cx,0x5566
 jne fail_regs
 cmp dx,0x7788
 jne fail_regs
 cmp si,0x99aa
 jne fail_regs
 cmp di,0xbbcc
 jne fail_regs
 cmp bp,0xddee
 jne fail_regs
 cmp sp,0xff00
 jne fail_stack
 mov ax,ss
 cmp ax,0x2000
 jne fail_segments
 mov ax,ds
 cmp ax,EXPECT_DS
 jne fail_segments
 mov ax,es
 cmp ax,EXPECT_ES
 jne fail_segments
 cmp word [ss:0xff00],0x5aa5
 jne fail_stack
 cmp word [ss:0xfe00],0xa55a
 jne fail_stack
 mov ax,[cs:returned_flags]
 and ax,0x0fd5 ; Defined arithmetic flags plus TF/IF/DF; exclude reserved bits.
 cmp byte [cs:phase],0
 jne check_clear
 cmp ax,0x0445
 jne fail_flags
 mov byte [cs:phase],1
 jmp again
check_clear:
 cmp ax,0x0444
 jne fail_flags
 mov al,0x10
 jmp finish
fail_regs:
 mov al,0x21
 jmp finish
fail_segments:
 mov al,0x22
 jmp finish
fail_stack:
 mov al,0x23
 jmp finish
fail_flags:
 mov al,0x24
finish:
 out 0xf4,al
 cli
 hlt
 jmp finish
section .text
global fixture_read_flags
fixture_read_flags:
 pushf
 pop ax
 ; Force interrupt preservation of caller-save registers across a C call.
 mov cx,0xcafe
 mov dx,0xbeef
 ret
section .data
returned_flags: dw 0
phase: db 0
flags_clear: dw 0x0446
flags_set: dw 0x0447
