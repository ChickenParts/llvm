; Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

bits 16
section .start
global _start
extern probe
extern report_and_check
extern __bss_start
extern __bss_size

_start:
  cli
  cld
  mov ax, cs
  mov ds, ax
  mov es, ax
  mov ss, ax
  mov sp, 0xff00
  mov di, __bss_start
  mov cx, __bss_size
  xor ax, ax
  rep stosb
  call probe
  call report_and_check
  out 0xf4, al
.halt:
  hlt
  jmp .halt
