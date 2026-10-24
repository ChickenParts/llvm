; Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

bits 16
cpu 8086

%define RECEIPT_MAGIC          0
%define RECEIPT_VERSION        2
%define RECEIPT_RESULT         4
%define RECEIPT_HARNESS_CHECKS 60
%define RECEIPT_BOOT_FLAGS     62
%define RECEIPT_C_ENTRY_FLAGS  64
%define RECEIPT_C_RETURN_FLAGS 66
%define RECEIPT_BOOT_SS        68
%define RECEIPT_BOOT_SP        70
%define RECEIPT_C_ENTRY_SS     72
%define RECEIPT_C_ENTRY_SP     74
%define RECEIPT_C_RETURN_SS    76
%define RECEIPT_C_RETURN_SP    78
%define RECEIPT_BOOT_DS        80
%define RECEIPT_BOOT_ES        82
%define RECEIPT_C_ENTRY_DS     84
%define RECEIPT_C_ENTRY_ES     86
%define RECEIPT_C_RETURN_DS    88
%define RECEIPT_C_RETURN_ES    90
%define RECEIPT_BOOT_CS        92
%define RECEIPT_C_RETURN_CS    94

section .start
global _start
extern test_main
extern flags_runtime_receipt

_start:
  call clear_receipt
  pushf
  pop ax
  mov [cs:flags_runtime_receipt + RECEIPT_BOOT_FLAGS], ax
  mov ax, ss
  mov [cs:flags_runtime_receipt + RECEIPT_BOOT_SS], ax
  mov ax, sp
  mov [cs:flags_runtime_receipt + RECEIPT_BOOT_SP], ax
  mov ax, ds
  mov [cs:flags_runtime_receipt + RECEIPT_BOOT_DS], ax
  mov ax, es
  mov [cs:flags_runtime_receipt + RECEIPT_BOOT_ES], ax
  mov ax, cs
  mov [cs:flags_runtime_receipt + RECEIPT_BOOT_CS], ax

%ifdef DOS_COM
  ; DOS COM entry has a live DOS stack.  Save it, then use a canaried private
  ; stack for C and restore the DOS stack before INT 21h termination.
  test word [cs:flags_runtime_receipt + RECEIPT_BOOT_FLAGS], 0x0500
  jnz dos_bad_entry
  cli
  cld
  mov ax, cs
  mov ds, ax
  mov es, ax
  mov ss, ax
  mov sp, 0xff00
%else
  cli
  cld
  mov ax, 0x2000
  mov ss, ax
  mov sp, 0xff00
  mov ax, 0x1000
  mov ds, ax
  mov ax, 0x4000
  mov es, ax
%endif

  mov word [ss:0xff00], 0x5aa5
  mov word [ss:0xfd00], 0xa55a
  mov ax, ss
  mov [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_SS], ax
  mov ax, sp
  mov [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_SP], ax
  mov ax, ds
  mov [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_DS], ax
  mov ax, es
  mov [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_ES], ax

%ifdef DOS_COM
  ; The DOS entry flags are safe for C after verifying DF and TF are clear.
  mov ax, [cs:flags_runtime_receipt + RECEIPT_BOOT_FLAGS]
  push ax
  popf
%endif
  pushf
  pop ax
  mov [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_FLAGS], ax
  call test_main
  mov [cs:flags_runtime_receipt + RECEIPT_RESULT], ax
  pushf
  pop ax
  mov [cs:flags_runtime_receipt + RECEIPT_C_RETURN_FLAGS], ax
  mov ax, ss
  mov [cs:flags_runtime_receipt + RECEIPT_C_RETURN_SS], ax
  mov ax, sp
  mov [cs:flags_runtime_receipt + RECEIPT_C_RETURN_SP], ax
  mov ax, ds
  mov [cs:flags_runtime_receipt + RECEIPT_C_RETURN_DS], ax
  mov ax, es
  mov [cs:flags_runtime_receipt + RECEIPT_C_RETURN_ES], ax
  mov ax, cs
  mov [cs:flags_runtime_receipt + RECEIPT_C_RETURN_CS], ax
  cli
  ; Continue checking on the known test stack even if C returned with a
  ; corrupted SS:SP.  The captured return values below still expose it.
  mov ax, [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_SS]
  mov ss, ax
  mov sp, [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_SP]

  ; Compare only TF/IF/DF here.  Ordinary C instructions change arithmetic
  ; flags, so the harness must not treat those changes as a preservation bug.
  mov ax, [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_FLAGS]
  xor ax, [cs:flags_runtime_receipt + RECEIPT_C_RETURN_FLAGS]
  and ax, 0x0700
  jz .control_ok
  or word [cs:flags_runtime_receipt + RECEIPT_HARNESS_CHECKS], 0x0001
  mov word [cs:flags_runtime_receipt + RECEIPT_RESULT], 0x0027
.control_ok:
  mov ax, [cs:flags_runtime_receipt + RECEIPT_C_RETURN_SS]
  cmp ax, [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_SS]
  jne .segment_bad
  mov ax, [cs:flags_runtime_receipt + RECEIPT_C_RETURN_DS]
  cmp ax, [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_DS]
  jne .segment_bad
  mov ax, [cs:flags_runtime_receipt + RECEIPT_C_RETURN_ES]
  cmp ax, [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_ES]
  jne .segment_bad
  mov ax, [cs:flags_runtime_receipt + RECEIPT_C_RETURN_CS]
  cmp ax, [cs:flags_runtime_receipt + RECEIPT_BOOT_CS]
  jne .segment_bad
  jmp .segments_ok
.segment_bad:
  or word [cs:flags_runtime_receipt + RECEIPT_HARNESS_CHECKS], 0x0002
  mov word [cs:flags_runtime_receipt + RECEIPT_RESULT], 0x0024
.segments_ok:
  mov ax, [cs:flags_runtime_receipt + RECEIPT_C_RETURN_SP]
  cmp ax, [cs:flags_runtime_receipt + RECEIPT_C_ENTRY_SP]
  jne .stack_bad
  cmp word [ss:0xff00], 0x5aa5
  jne .stack_bad
  cmp word [ss:0xfd00], 0xa55a
  jne .stack_bad
  jmp .stack_ok
.stack_bad:
  or word [cs:flags_runtime_receipt + RECEIPT_HARNESS_CHECKS], 0x0004
  mov word [cs:flags_runtime_receipt + RECEIPT_RESULT], 0x0025
.stack_ok:

%ifdef DOS_COM
  jmp dos_report

dos_bad_entry:
  or word [cs:flags_runtime_receipt + RECEIPT_HARNESS_CHECKS], 0x0001
  mov word [cs:flags_runtime_receipt + RECEIPT_RESULT], 0x0027
dos_report:
  mov ax, [cs:flags_runtime_receipt + RECEIPT_RESULT]
  cmp ax, 0
  je dos_pass
  cmp ax, 0x0011
  je dos_no386
  cmp ax, 0x0012
  je dos_noac
  cmp ax, 0x0013
  je dos_nocpuid
  cmp ax, 0x0020
  je dos_fail16
  cmp ax, 0x0021
  je dos_fail32
  cmp ax, 0x0022
  je dos_failcpuid
  cmp ax, 0x0027
  je dos_failcontrol
  ; A harness-level segment or stack failure has a dedicated marker.
  cmp ax, 0x0024
  je dos_failsegment
  cmp ax, 0x0025
  je dos_failstack
  mov dx, msg_fail
  mov al, 0x2f
  jmp dos_finish
dos_pass:
  mov dx, msg_pass
  xor al, al
  jmp dos_finish
dos_no386:
  mov dx, msg_no386
  mov al, 1
  jmp dos_finish
dos_noac:
  mov dx, msg_noac
  mov al, 2
  jmp dos_finish
dos_nocpuid:
  mov dx, msg_nocpuid
  mov al, 3
  jmp dos_finish
dos_fail16:
  mov dx, msg_fail16
  mov al, 0x20
  jmp dos_finish
dos_fail32:
  mov dx, msg_fail32
  mov al, 0x21
  jmp dos_finish
dos_failcpuid:
  mov dx, msg_failcpuid
  mov al, 0x22
  jmp dos_finish
dos_failcontrol:
  mov dx, msg_failcontrol
  mov al, 0x27
  jmp dos_finish
dos_failsegment:
  mov dx, msg_failsegment
  mov al, 0x24
  jmp dos_finish
dos_failstack:
  mov dx, msg_failstack
  mov al, 0x25
dos_finish:
  mov [cs:dos_exit_code], al
  mov [cs:dos_message], dx
  cli
  mov ax, [cs:flags_runtime_receipt + RECEIPT_BOOT_SS]
  mov ss, ax
  mov sp, [cs:flags_runtime_receipt + RECEIPT_BOOT_SP]
  mov ax, cs
  mov ds, ax
  mov ax, [cs:flags_runtime_receipt + RECEIPT_BOOT_ES]
  mov es, ax
  mov ax, [cs:flags_runtime_receipt + RECEIPT_BOOT_FLAGS]
  and ax, 0xfaff              ; Keep IF; clear unsafe entry TF/DF for INT 21h.
  push ax
  popf
  mov dx, [cs:dos_message]
  mov ah, 0x09
  int 0x21
  mov ax, 0x4c00
  mov al, [cs:dos_exit_code]
  int 0x21

%else
  mov al, [cs:flags_runtime_receipt + RECEIPT_RESULT]
  out 0xf4, al
  cli
.halt:
  hlt
  jmp .halt
%endif

section .text
clear_receipt:
  pushf
  push ax
  push cx
  push di
  push es
  cld
  mov ax, cs
  mov es, ax
  mov di, flags_runtime_receipt
  mov cx, 48
  xor ax, ax
  rep stosw
  mov word [cs:flags_runtime_receipt + RECEIPT_MAGIC], 0xf242
  mov word [cs:flags_runtime_receipt + RECEIPT_VERSION], 1
  mov word [cs:flags_runtime_receipt + RECEIPT_RESULT], 0xffff
  pop es
  pop di
  pop cx
  pop ax
  popf
  ret

%ifdef DOS_COM
section .data
dos_message: dw 0
dos_exit_code: db 0
msg_pass: db 'IA16-FLAGS: PASS', 13, 10, '$'
msg_no386: db 'IA16-FLAGS: LIMITED-NO-386', 13, 10, '$'
msg_noac: db 'IA16-FLAGS: LIMITED-NO-AC', 13, 10, '$'
msg_nocpuid: db 'IA16-FLAGS: LIMITED-NO-CPUID', 13, 10, '$'
msg_fail16: db 'IA16-FLAGS: FAIL-FLAGS16', 13, 10, '$'
msg_fail32: db 'IA16-FLAGS: FAIL-EFLAGS32', 13, 10, '$'
msg_failcpuid: db 'IA16-FLAGS: FAIL-CPUID', 13, 10, '$'
msg_failcontrol: db 'IA16-FLAGS: FAIL-CONTROL', 13, 10, '$'
msg_failsegment: db 'IA16-FLAGS: FAIL-SEGMENTS', 13, 10, '$'
msg_failstack: db 'IA16-FLAGS: FAIL-STACK', 13, 10, '$'
msg_fail: db 'IA16-FLAGS: FAIL-UNKNOWN', 13, 10, '$'
%endif

section .note.GNU-stack noalloc noexec nowrite progbits
