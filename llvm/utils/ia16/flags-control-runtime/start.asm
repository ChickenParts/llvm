; Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

bits 16
cpu 8086

section .start
global _start
extern control_probe_main

_start:
  pushf
  pop ax
  mov [cs:boot_flags], ax
  cli
  cld
  mov ax, cs
  mov ds, ax
  mov es, ax
  mov ss, ax
  mov sp, 0xff00

  ; Clear TF while keeping IF clear before entering generated C.
  pushf
  pop ax
  and ax, 0xfeff
  push ax
  popf

  ; Hold maskable IRQs while the test briefly sets IF. NMI is outside this
  ; fixture's scope. The original masks are restored before debug-exit.
  in al, 0x21
  mov [cs:pic_master_mask], al
  in al, 0xa1
  mov [cs:pic_slave_mask], al
  mov al, 0xff
  out 0x21, al
  out 0xa1, al

  mov word [ss:0xff00], 0x5aa5
  mov word [ss:0xfd00], 0xa55a
  mov ax, ss
  mov [cs:c_entry_ss], ax
  mov ax, sp
  mov [cs:c_entry_sp], ax
  mov ax, ds
  mov [cs:c_entry_ds], ax
  mov ax, es
  mov [cs:c_entry_es], ax

  call control_probe_main
  mov [cs:result], ax
  pushf
  pop ax
  mov [cs:c_return_flags], ax
  mov ax, ss
  mov [cs:c_return_ss], ax
  mov ax, sp
  mov [cs:c_return_sp], ax
  mov ax, ds
  mov [cs:c_return_ds], ax
  mov ax, es
  mov [cs:c_return_es], ax

  ; Establish a clean environment for the remaining assembly bookkeeping.
  cli
  cld
  mov ax, [cs:c_return_flags]
  and ax, 0x0700
  jz .flags_ok
  mov word [cs:result], 0x27
.flags_ok:
  mov ax, [cs:c_entry_ss]
  mov ss, ax
  mov sp, [cs:c_entry_sp]
  mov ax, [cs:c_return_ss]
  cmp ax, [cs:c_entry_ss]
  jne .stack_bad
  mov ax, [cs:c_return_sp]
  cmp ax, [cs:c_entry_sp]
  jne .stack_bad
  cmp word [ss:0xff00], 0x5aa5
  jne .stack_bad
  cmp word [ss:0xfd00], 0xa55a
  jne .stack_bad
  mov ax, [cs:c_return_ds]
  cmp ax, [cs:c_entry_ds]
  jne .segment_bad
  mov ax, [cs:c_return_es]
  cmp ax, [cs:c_entry_es]
  je .restore_pic
.segment_bad:
  mov word [cs:result], 0x26
  jmp .restore_pic
.stack_bad:
  mov word [cs:result], 0x25
.restore_pic:
  mov al, [cs:pic_master_mask]
  out 0x21, al
  mov al, [cs:pic_slave_mask]
  out 0xa1, al
  mov al, [cs:result]
  out 0xf4, al
  cli
.halt:
  hlt
  jmp .halt

section .data
boot_flags:       dw 0
pic_master_mask:  db 0
pic_slave_mask:   db 0
result:           dw 0
c_entry_ss:       dw 0
c_entry_sp:       dw 0
c_entry_ds:       dw 0
c_entry_es:       dw 0
c_return_flags:   dw 0
c_return_ss:      dw 0
c_return_sp:      dw 0
c_return_ds:      dw 0
c_return_es:      dw 0
