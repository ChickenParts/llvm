; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
org 0x7c00

%define LOAD_SEGMENT 0x1000

  cli
  xor ax, ax
  mov ss, ax
  mov sp, 0x7c00
  mov ds, ax
  sti
  mov ax, LOAD_SEGMENT
  mov es, ax
  xor bx, bx
  mov ax, 0x0210
  mov cx, 2
  xor dh, dh
  int 0x13
  jc fail
  jmp LOAD_SEGMENT:0
fail:
  mov al, 0x30
  out 0xf4, al
  hlt
  jmp $-1
times 510-($-$$) db 0
dw 0xaa55
