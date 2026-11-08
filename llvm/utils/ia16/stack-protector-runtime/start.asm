; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
section .start
global _start
extern protected
_start:
  cli
  cld
  mov ax, cs
  mov ds, ax
  mov es, ax
  mov ax, 0x2000
  mov ss, ax
  mov sp, 0xff00
  mov ax, 0x1234
  push ax
  call protected
  add sp, 2
%ifdef CORRUPT
  jmp fail
%else
  cmp ax, 0x1234
  jne fail
  jmp pass
%endif

global touch
touch:
  ret

global corrupt
corrupt:
  ; The tested small-model frame saves its two-byte guard at SS:BP-2.
  mov word [ss:bp-2], 0
  ret

global __stack_chk_fail
__stack_chk_fail:
%ifdef CORRUPT
  jmp pass
%else
  jmp fail
%endif
pass:
  mov al, 0x10
  out 0xf4, al
  jmp $
fail:
  mov al, 0x12
  out 0xf4, al
  jmp $
section .data
global __stack_chk_guard
__stack_chk_guard: dw 0x6a3b
