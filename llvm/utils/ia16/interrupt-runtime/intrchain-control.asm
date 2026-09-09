bits 16
cpu 8086
section .text
global chain_test
extern chain_target
chain_test:
 pushf
 push bx
 push cx
 push dx
 push si
 push di
 push bp
 push ds
 push es
 mov ax,0x1111
 mov ds,ax
 mov ax,0x2222
 mov es,ax
 mov ax,0x1122
 mov bx,0x3344
 mov cx,0x5566
 mov dx,0x7788
 mov si,0x99aa
 mov di,0xbbcc
 mov bp,0xddee
 push word [cs:live_flags]
 popf
 push word [cs:frame_flags]
 push cs
 call chain_target
 pushf
 pop word [cs:output_flags]
 cmp ax,0xa123
 jne bad
 cmp bx,0x3344
 jne bad
 cmp cx,0x5566
 jne bad
 cmp dx,0x7788
 jne bad
 cmp si,0x99aa
 jne bad
 cmp di,0xbbcc
 jne bad
 cmp bp,0xddee
 jne bad
 mov ax,ds
 cmp ax,0x5000
 jne bad
 mov ax,es
 cmp ax,0x6000
 jne bad
 mov ax,[cs:output_flags]
 and ax,0x0fd5
 cmp ax,0x0444
 jne bad
 pop es
 pop ds
 pop bp
 pop di
 pop si
 pop dx
 pop cx
 pop bx
 popf
 cld
 mov ax,0x10
 ret
bad:
 mov al,0x27
 out 0xf4,al
 hlt
section .data
live_flags: dw 0x0447
frame_flags: dw 0x0747
output_flags: dw 0
