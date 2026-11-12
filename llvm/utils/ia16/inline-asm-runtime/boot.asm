bits 16
cpu 8086
org 0x7c00
  jmp 0:start
start:
  cli
  xor ax, ax
  mov ds, ax
  mov ss, ax
  mov sp, 0x7c00
  sti
  mov ax, 0x1000
  mov es, ax
  xor bx, bx
  mov ax, 0x0210
  mov cx, 0x0002
  xor dh, dh
  int 0x13
  jc fail
  cli
  mov ax, 0x2000
  mov es, ax
  mov word [es:0x3000], 0
  mov word [es:0x3006], 3
  mov ax, 0x4000
  mov ds, ax
  mov word [0x3000], 0x55aa
  mov ax, 0x3000
  mov ss, ax
  mov sp, 0x1000
  jmp 0x1000:0
fail:
  mov al, 'B'
  out 0xe9, al
  mov al, 0x11
  out 0xf4, al
  cli
halt: hlt
  jmp halt
times 510-($-$$) db 0
dw 0xaa55
