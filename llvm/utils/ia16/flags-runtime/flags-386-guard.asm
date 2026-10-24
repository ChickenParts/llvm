; Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

bits 16
cpu 8086
section .text

global fixture_386_flags_probe
fixture_386_flags_probe:
  ; Keep the original image on the stack and use CX to preserve it while the
  ; challenge runs with IF clear.  Never touch TF or DF.  This routine uses
  ; only 8086 instructions and restores FLAGS before returning.
  pushf
  pop cx
  cli
  mov ax, cx
  and ax, 0xfdff
  xor ax, 0x7000
  push ax
  popf
  pushf
  pop ax
  xor ax, cx
  and ax, 0x7000
  push cx
  popf
  ret

section .note.GNU-stack noalloc noexec nowrite progbits
