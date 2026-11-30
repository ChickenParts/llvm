bits 16
org 0x7c00

start:
  cli
  xor ax, ax
  mov ds, ax
  mov es, ax
  mov ss, ax
  mov sp, 0x7c00
  mov [0x0500], dl

  mov bx, 0x6000
  mov ax, 0x0201
  xor cx, cx
  mov cl, 3
  xor dx, dx
  mov dl, [0x0500]
  int 0x13
  jc halt
  jmp 0x0000:0x6000

halt:
  cli
  hlt
  jmp halt

times 510-($-$$) db 0
dw 0xaa55
