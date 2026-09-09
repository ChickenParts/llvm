; Independent context oracle for the compiler-only runtime checker.
bits 16
cpu 8086
section .text
global handler
extern fixture_read_flags
handler:
 push bp
 push di
 push si
 push bx
 push dx
 push cx
 push ax
 push ds
 push es
 mov bp,sp
 cld
 call fixture_read_flags
 test ax,0x400
 jnz bad
 mov word [ss:bp+0],0x6000
 mov word [ss:bp+2],0x5000
 mov word [ss:bp+4],0xa123
 mov word [ss:bp+10],0xb234
 xor word [ss:bp+22],1
 pop es
 pop ds
 pop ax
 pop cx
 pop dx
 pop bx
 pop si
 pop di
 pop bp
 iret
bad:
 mov al,0x20
 out 0xf4,al
 hlt
