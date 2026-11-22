bits 16
cpu 8086
%ifndef CHAIN_INPUT_FLAGS
%define CHAIN_INPUT_FLAGS 0x0747
%endif
%ifndef CHAIN_RETURN_FLAGS
%define CHAIN_RETURN_FLAGS 0x0446
%endif
%assign CHAIN_EXPECTED_LIVE_FLAGS (CHAIN_INPUT_FLAGS & 0x0cd5)
%assign CHAIN_EXPECTED_FRAME_FLAGS (CHAIN_INPUT_FLAGS & 0x0fd5)
section .start
global _start
extern chain_test
_start:
 cli
 mov al,0xff
 out 0x21,al
 out 0xa1,al
 mov ax,0x2000
 mov ss,ax
 mov sp,0xff00
 mov word [ss:0xff00],0x5aa5
 mov word [ss:0xfc00],0xa55a
 mov ax,0x3000
 mov ds,ax
 mov ax,0x4000
 mov es,ax
 cld
 ; Both caller IF values: output target frame always clears IF.
 call chain_test
 cmp ax,0x10
 jne finish
 pushf
 pop bx
 test bx,0x0600
 jnz fail_c_flags
 call check_stack
 sti
 call chain_test
 cmp ax,0x10
 jne finish
 pushf
 pop bx
 and bx,0x0600
 cmp bx,0x0200
 jne fail_c_flags
 call check_stack
 mov al,0x10
finish:
 out 0xf4,al
 cli
 hlt
 jmp finish
check_stack:
 ; CALL itself consumes two bytes.
 cmp sp,0xfefe
 jne fail_stack
 cmp word [ss:0xff00],0x5aa5
 jne fail_stack
 cmp word [ss:0xfc00],0xa55a
 jne fail_stack
 ret
fail_c_flags:
 mov al,0x26
 jmp finish
fail_stack:
 mov al,0x23
 jmp finish
section .text
global chain_target
chain_target:
 pushf
 pop word [cs:entry_flags]
 cmp ax,0x1122
 jne fail_input
 cmp bx,0x3344
 jne fail_input
 cmp cx,0x5566
 jne fail_input
 cmp dx,0x7788
 jne fail_input
 cmp si,0x99aa
 jne fail_input
 cmp di,0xbbcc
 jne fail_input
 cmp bp,0xddee
 jne fail_input
 mov ax,ds
 cmp ax,0x1111
 jne fail_input
 mov ax,es
 cmp ax,0x2222
 jne fail_input
 mov ax,ss
 cmp ax,0x2000
 jne fail_input
 mov ax,[cs:entry_flags]
 and ax,0x0fd5
 cmp ax,CHAIN_EXPECTED_LIVE_FLAGS
 jne fail_target_flags
 push bp
 mov bp,sp
 mov ax,[ss:bp+6]
 and ax,0x0fd5
 cmp ax,CHAIN_EXPECTED_FRAME_FLAGS
 jne fail_target_flags
 mov word [ss:bp+6],CHAIN_RETURN_FLAGS
 pop bp
 mov ax,0x5000
 mov ds,ax
 mov ax,0x6000
 mov es,ax
 mov ax,0xa123
 iret
fail_input:
 mov al,0x28
 jmp finish
fail_target_flags:
 mov al,0x29
 jmp finish

global chain_read_state
chain_read_state:
 pushf
 pop ax
 push ax
 mov ax,ds
 cmp ax,0x3000
 jne fail_c_segments
 mov ax,es
 cmp ax,0x4000
 jne fail_c_segments
 mov ax,ss
 cmp ax,0x2000
 jne fail_c_segments
 pop ax
 ret
fail_c_segments:
 mov al,0x22
 jmp finish

global chain_seed
chain_seed:
 mov ax,0x1357
 ret
section .data
entry_flags: dw 0
