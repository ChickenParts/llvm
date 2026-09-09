bits 16
org 0x7c00
 cli
 xor ax,ax
 mov ss,ax
 mov sp,0x7c00
 mov ds,ax
 sti
 mov ax,0x1000
 mov es,ax
 xor bx,bx
 mov ax,0x0210
 mov cx,2
 xor dh,dh
 int 0x13
 jc fail
 jmp 0x1000:0
fail: mov al,0x14
 out 0xf4,al
 hlt
 times 510-($-$$) db 0
 dw 0xaa55
