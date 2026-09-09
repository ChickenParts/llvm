; Independent oracle for the fixture harness, not application implementation.
bits 16
cpu 8086
section .text
global handler
extern fixture_read_flags
handler:
 push bp
 mov bp,sp
 push ax
 push cx
 push dx
 cld
 call fixture_read_flags
 test ax,0x400
 jnz bad
 xor word [ss:bp+6],1
 pop dx
 pop cx
 pop ax
 pop bp
 iret
bad:
 mov al,0x20
 out 0xf4,al
 hlt
