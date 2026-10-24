; Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

bits 16
cpu 8086
org 0x7c00

  cli
  xor ax, ax
  mov ss, ax
  mov sp, 0x7c00
  mov ds, ax
  sti
  mov ax, 0x1000
  mov es, ax
  xor bx, bx
  mov ax, 0x0208           ; Read sectors 2 through 9: safe on 9-sector media.
  mov cx, 2                ; Cylinder 0, sector 2.
  xor dh, dh               ; Head 0.
  int 0x13
  jc boot_fail
  jmp 0x1000:0

boot_fail:
  mov al, 0x14
  out 0xf4, al
  cli
boot_halt:
  hlt
  jmp boot_halt

times 510-($-$$) db 0
dw 0xaa55
