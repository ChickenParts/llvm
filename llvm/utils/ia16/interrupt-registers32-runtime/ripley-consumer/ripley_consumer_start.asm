bits 16
cpu 8086
section .start
global _start
extern ripley_int15_handler
extern ripley_probe_start
extern ripley_fallback_vector
extern floppy_old15

_start:
  cli
  mov ax, 0x2000
  mov ss, ax
  mov sp, 0xff00
  xor ax, ax
  mov es, ax

  mov word [es:0x54], ripley_int15_handler
  mov ax, cs
  mov word [es:0x56], ax
  mov word [es:0x84], int21_stub
  mov word [es:0x86], ax

  mov ds, ax
  mov es, ax
  mov word [floppy_old15], ripley_fallback_vector
  mov word [floppy_old15+2], ax
  jmp ripley_probe_start

section .text
int21_stub:
  cmp ah, 0x4c
  jne .return
  out 0xf4, al
  cli
.halt:
  hlt
  jmp .halt
.return:
  iret

global ripley_fallback_vector
ripley_fallback_vector:
  cmp ax, 0x1234
  jne .bad
  cmp bx, 0x3344
  jne .bad
  cmp cx, 0x5566
  jne .bad
  cmp dx, 0x7788
  jne .bad
  mov ax, 0x5678
  mov bx, 0x9abc
  iret
.bad:
  mov al, 0x12
  out 0xf4, al
  cli
.bad_halt:
  hlt
  jmp .bad_halt

section .data
global floppy_old15
floppy_old15: dd 0

section .note.GNU-stack noalloc noexec nowrite progbits
