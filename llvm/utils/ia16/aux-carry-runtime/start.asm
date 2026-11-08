; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
section .start
global _start
extern cf_nonleaf, ax_cf_nonleaf, cf_far, probe, probe_far, exact_impl, exact_far_next, exact_es_clobber, exact_cf, exact_identity, exact_cf_false, exact_cf_true
_start:
  cli
  cld
  mov ax, cs
  mov ds, ax
  mov es, ax
  mov ss, ax
  mov sp, 0xff00
  mov bx, 0x1234
  mov cx, 0x5678
  mov dx, 0x3579
  mov si, 0x2468
  mov di, 0x1357
  mov ax, 1
  call cf_nonleaf
%ifdef CONTROL_CALLER
  jc fail
%else
  jnc fail
%endif
  cmp bx, 0x1234
  jne fail
  cmp cx, 0x5678
  jne fail
  cmp dx, 0x3579
  jne fail
  cmp si, 0x2468
  jne fail
  cmp di, 0x1357
  jne fail
  xor ax, ax
  call cf_nonleaf
  jc fail
  mov ax, 0xffff
  mov dx, 1
  call ax_cf_nonleaf
  jnc fail
  cmp ax, 0xffff
  jne fail
  mov bx, 0x1234
  call exact_impl
  cmp ax, 0x1235
  jne fail
%ifdef CONTROL_EXACT_CALLER
  cmp bx, 0x1235
%else
  cmp bx, 0x1234
%endif
  jne fail
  mov ax, 0x6543
  call exact_identity
%ifdef CONTROL_IDENTITY
  cmp ax, 0x6542
%else
  cmp ax, 0x6543
%endif
  jne fail
  mov ax, 0x6543
  mov bx, 0x1234
  mov cx, 0x5678
  mov dx, 0x3579
  mov si, 0x2468
  mov di, 0x1357
  call exact_cf_false
%ifdef CONTROL_CONST_CF
  jnc fail
%else
  jc fail
%endif
  call check_exact_sentinels
  mov ax, 0x6543
  mov bx, 0x1234
  mov cx, 0x5678
  mov dx, 0x3579
  mov si, 0x2468
  mov di, 0x1357
  call exact_cf_true
  jnc fail
  call check_exact_sentinels
  mov ax, 0x2000
  mov es, ax
  mov di, 0x1234
  mov ax, 0x3000
  call exact_far_next
  cmp bx, 0x1235
  jne fail
  mov ax, es
  cmp ax, 0x2000
  jne fail
  call exact_es_clobber
  mov ax, es
  cmp ax, 0x2000
  jne fail
  mov ax, 1
  call exact_cf
  jnc fail
  xor ax, ax
  call exact_cf
  jc fail
  mov ax, es
  cmp ax, 0x2000
  jne fail
  mov ax, cs
  mov es, ax
  mov ax, 0xffff
  xor dx, dx
  call ax_cf_nonleaf
  jc fail
  cmp ax, 0xffff
  jne fail
  mov ax, 1
  push cs
  call cf_far
  jnc fail
  xor ax, ax
  push cs
  call cf_far
  jc fail
  mov ax, asm_far_cf_set
  mov dx, cs
  call probe_far
  cmp ax, 1
  jne fail
  mov ax, asm_far_cf_clear
  mov dx, cs
  call probe_far
  test ax, ax
  jnz fail
  call probe
  cmp ax, 1
  jne fail
  mov al, 'P'
  out 0xe9, al
  xor al, al
  out 0xf4, al
  jmp halt
fail:
  mov al, 'F'
  out 0xe9, al
  mov al, 1
  out 0xf4, al
halt:
  hlt
  jmp halt

global helper
check_exact_sentinels:
  cmp ax, 0x6543
  jne fail
  cmp bx, 0x1234
  jne fail
  cmp cx, 0x5678
  jne fail
  cmp dx, 0x3579
  jne fail
  cmp si, 0x2468
  jne fail
  cmp di, 0x1357
  jne fail
  ret
helper:
  push bp
  mov bp, sp
  mov ax, [ss:bp+4]
  pop bp
  ret

global asm_cf_set, asm_cf_clear, asm_ax_cf_set, asm_ax_cf_clear, asm_exact_ax
asm_cf_set:
%ifdef CONTROL_BOOL
  clc
%else
  stc
%endif
  ret
asm_cf_clear:
  clc
  ret
asm_ax_cf_set:
%ifdef CONTROL_AX
  mov ax, 0xfffe
%else
  mov ax, 0xffff
%endif
  stc
  ret
asm_ax_cf_clear:
  mov ax, 0xffff
  clc
  ret
asm_far_cf_set:
  stc
  retf
asm_far_cf_clear:
  clc
  retf
asm_exact_ax:
  mov ax, bx
  inc ax
%ifdef CONTROL_EXACT
  inc bx
%endif
  ret
