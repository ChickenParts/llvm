; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
section .start
global _start
extern probe, callee_ds, callee_ds_cf, callee_change_ds, result_ds, result_ds_preserved, result_ds_resident, resident, resident_far_segment, resident_far_offset
%ifdef C_SOURCE
extern c_packed
%endif
_start:
  cli
  cld
  mov ax, 0x3000
  mov ss, ax
  mov sp, 0xff00
  mov ax, 0x2000
  mov ds, ax
%ifdef FAR_DATA
  mov ax, resident_far_segment
  mov es, ax
  mov bx, resident_far_offset
  mov word [es:bx], 0x6a5b
%else
  mov word [resident], 0x6a5b
%endif
  call probe
  cmp ax, 1
  jne fail
  mov ax, ds
%ifdef CONTROL_RESTORE
  cmp ax, 0x2001
%else
  cmp ax, 0x2000
%endif
  jne fail
%ifdef CONTROL_ENTRY_DS
  mov ax, 0x4001
%else
  mov ax, 0x4000
%endif
  mov ds, ax
  mov si, 0x1234
%ifdef CONTROL_ENTRY_AX
  mov ax, 0x3332
%else
  mov ax, 0x3333
%endif
  call callee_ds
  cmp ax, 1
  jne fail
  mov ax, ds
  cmp ax, 0x4000
  jne fail
  mov si, 0x1234
  mov ax, 1
  call callee_ds_cf
%ifdef CONTROL_ENTRY_CF
  jc fail
%else
  jnc fail
%endif
  mov ax, ds
  cmp ax, 0x4000
  jne fail
  mov si, 0x1234
  xor ax, ax
  call callee_ds_cf
  jc fail
  mov ax, ds
  cmp ax, 0x4000
  jne fail
  mov ax, 0x2000
  mov ds, ax
  mov ax, 0x7654
  call callee_change_ds
  cmp ax, 0x7654
  jne fail
  mov ax, ds
  cmp ax, 0x2000
  jne fail
  mov ax, 0x7654
  call result_ds_resident
  cmp ax, 0x7654
  jne fail
  mov ax, ds
  cmp ax, 0x2000
  jne fail
  cmp bx, 0x4567
  jne fail
  mov ax, 0x7654
  call result_ds
  cmp ax, 0x7654
  jne fail
  mov ax, ds
%ifdef CONTROL_RESULT_SEG
  cmp ax, 0x5001
%else
  cmp ax, 0x5000
%endif
  jne fail
  cmp bx, 0x4567
  jne fail
  mov ax, 0x4000
  mov ds, ax
  mov si, 0x1234
  mov ax, 0x7654
  mov cx, 0x5678
  mov dx, 0x3579
  mov di, 0x2468
  call result_ds_preserved
%ifdef CONTROL_RESULT_REG
  cmp ax, 0x7653
%else
  cmp ax, 0x7654
%endif
  jne fail
  cmp cx, 0x5678
  jne fail
  cmp dx, 0x3579
  jne fail
  cmp si, 0x1234
  jne fail
  cmp di, 0x2468
  jne fail
  mov ax, ds
  cmp ax, 0x4000
  jne fail
  cmp bx, 0x1235
  jne fail
  mov ax, 0x2000
  mov ds, ax
%ifdef C_SOURCE
  mov ax, 0xffff
  mov dx, 1
  call c_packed
%ifdef CONTROL_PACKED
  jc fail
%else
  jnc fail
%endif
  cmp ax, 0xffff
  jne fail
  mov ax, 0xffff
  xor dx, dx
  call c_packed
  jc fail
  cmp ax, 0xffff
  jne fail
%endif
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

global asm_roundtrip
asm_roundtrip:
  mov ax, ds
%ifdef CONTROL_DS
  cmp ax, 0x4001
%else
  cmp ax, 0x4000
%endif
  jne fail
  cmp si, 0x1234
  jne fail
  mov ax, 0x5000
  mov ds, ax
  mov bx, 0x4567
  ret

global asm_io
asm_io:
  push ax
  mov al, 'I'
%ifndef CONTROL_NO_IO
  out 0xe9, al
%endif
  pop ax
  ret

global asm_change_ds
asm_change_ds:
  push ax
  mov ax, 0x6000
  mov ds, ax
  pop ax
  ret

global asm_ds_cf
asm_ds_cf:
  mov ax, ds
  cmp ax, 0x4000
  jne fail
  cmp si, 0x1234
  jne fail
  stc
  ret

global asm_ds_cf_clear
asm_ds_cf_clear:
  mov ax, ds
  cmp ax, 0x4000
  jne fail
  cmp si, 0x1234
  jne fail
  clc
  ret

global asm_packed_set, asm_packed_clear
asm_packed_set:
  mov ax, 0xffff
  stc
  ret
asm_packed_clear:
  mov ax, 0xffff
  clc
  ret
