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
%ifdef FAR_CODE
  push cs
%endif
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
%ifdef FAR_CODE
  retf
%else
  ret
%endif

global corrupt
corrupt:
  ; The fixture checks both words of the far-data guard independently.
%ifdef FAR_DATA
%ifdef CORRUPT_HIGH
  mov word [ss:bp-8], 0
%else
  mov word [ss:bp-10], 0
%endif
%else
  mov word [ss:bp-2], 0
%endif
%ifdef FAR_CODE
  retf
%else
  ret
%endif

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
__stack_chk_guard: dw 0x6a3b, 0x719c
