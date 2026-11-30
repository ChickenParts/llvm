bits 16
org 0x6000

start:
  cli
  xor ax, ax
  mov ds, ax
  mov es, ax
  mov ss, ax
  mov sp, 0x9000

  mov bx, 0x7c00
  mov ax, 0x0204
  xor cx, cx
  mov cl, 4
  xor dx, dx
  mov dl, [0x0500]
  int 0x13
  jc halt

  cli
  xor ax, ax
  mov ss, ax
  mov sp, 0x9000
  %assign i 0
  %rep 12
    mov word [0x8fe8 + i * 2], 0xa500 + i * 0x11
    %assign i i + 1
  %endrep
  std

  %if BIOS_FORM == 0
    jmp 0x0000:0x7c00
  %else
    jmp 0x07c0:0x0000
  %endif

halt:
  cli
  hlt
  jmp halt

times 512-($-$$) db 0
