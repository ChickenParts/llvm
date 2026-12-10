bits 16
cpu 8086
section .start
global _start
extern int15_handler
extern e820_service
extern fallback_vector

%ifndef FIRMWARE_CF
%define FIRMWARE_CF 1
%endif

_start:
  cli
  mov al, 0xff
  out 0x21, al
  out 0xa1, al
  mov ax, 0x2000
  mov ss, ax
  mov sp, 0xff00
  xor ax, ax
  mov es, ax
  mov word [es:0x54], int15_handler
  mov ax, cs
  mov word [es:0x56], ax
  mov ax, 0x3000
  mov ds, ax
  mov ax, 0x4000
  mov es, ax

  cpu 386
  mov eax, 0xa1a1e820
  mov ebx, 0xb2b23344
  mov ecx, 0xc3c35566
  mov edx, 0x534d4150
  mov si, 0x99aa
  mov di, 0xbbcc
  mov bp, 0xddee
  push word (0x0c46 | FIRMWARE_CF)
  popf
  int 0x15
  pushf
  pop word [cs:flags_out]
  cmp eax, 0x534d4150
  je .e820_ok
  cmp eax, 0xbad00011
  je fail_input_eax
  cmp eax, 0xbad00012
  je fail_input_ebx
  cmp eax, 0xbad00013
  je fail_input_ecx
  cmp eax, 0xbad00014
  je fail_input_edx
  cmp eax, 0xbad00015
  je fail_input_ax
  cmp eax, 0xbad00016
  je fail_input_segments
  cmp eax, 0xbad00017
  je fail_input_saved_regs
  cmp eax, 0xbad00018
  je fail_input_flags
  cmp eax, 0xbad00021
  je fail_mix
  cmp eax, 0xbad00022
  je fail_chain_eax
  cmp eax, 0xbad00023
  je fail_chain_ebx
  cmp eax, 0xbad00024
  je fail_chain_ecx
  cmp eax, 0xbad00025
  je fail_chain_edx
  cmp eax, 0xbad00026
  je fail_chain_segments
  cmp eax, 0xbad00027
  je fail_chain_saved_regs
  cmp eax, 0xbad00028
  je fail_chain_flags
  jne fail_e820_regs
.e820_ok:
  cmp ebx, 0xb2b2beef
  jne fail_output_ebx
  cmp ecx, 0xc3c30018
  jne fail_output_ecx
  cmp edx, 0xd4d4eeff
  jne fail_output_edx
  cmp si, 0x9aab
  jne fail_output_si
  cmp di, 0xbbcd
  jne fail_output_di
  cmp bp, 0xddf0
  jne fail_output_bp
  mov ax, ds
  cmp ax, 0x5000
  jne fail_e820_segments
  mov ax, es
  cmp ax, 0x6000
  jne fail_e820_segments
  mov ax, ss
  cmp ax, 0x2000
  jne fail_e820_segments
  cmp sp, 0xff00
  jne fail_e820_segments
  mov ax, [cs:flags_out]
  and ax, 0x0fd5
  cmp ax, (0x0444 | FIRMWARE_CF)
  jne fail_e820_flags

  ; Legacy services execute only the 8086 dispatcher path and preserve all
  ; unedited high halves on a 386 CPU.
  cpu 8086
  mov ax, 0x3000
  mov ds, ax
  mov ax, 0x4000
  mov es, ax
  cpu 386
  mov eax, 0xa1a18800
  mov ebx, 0xb2b23344
  mov ecx, 0xc3c35566
  mov edx, 0xd4d47788
  int 0x15
  cmp eax, 0xa1a10040
  jne fail_legacy
  cmp ebx, 0xb2b23344
  jne fail_legacy
  cmp ecx, 0xc3c35566
  jne fail_legacy
  cmp edx, 0xd4d47788
  jne fail_legacy

  mov eax, 0xa1a1e801
  mov ebx, 0xb2b23344
  mov ecx, 0xc3c35566
  mov edx, 0xd4d47788
  int 0x15
  cmp eax, 0xa1a10000
  jne fail_legacy
  cmp ebx, 0xb2b23344
  jne fail_legacy
  cmp ecx, 0xc3c35566
  jne fail_legacy
  cmp edx, 0xd4d47788
  jne fail_legacy

  ; Unknown services use the original 16-bit IRET chain ABI.
  mov ax, 0x1234
  mov bx, 0x3344
  mov cx, 0x5566
  mov dx, 0x7788
  int 0x15
  cmp eax, 0xa1a15678
  jne fail_fallback
  cmp ebx, 0xb2b29abc
  jne fail_fallback
  cmp ecx, 0xc3c35566
  jne fail_fallback
  cmp edx, 0xd4d47788
  jne fail_fallback
  mov al, 0x10
  jmp finish

fail_e820_regs:     mov al, 0x21
  jmp finish
fail_output_ebx:    mov al, 0x42
  jmp finish
fail_output_ecx:    mov al, 0x43
  jmp finish
fail_output_edx:    mov al, 0x44
  jmp finish
fail_output_si:     mov al, 0x45
  jmp finish
fail_output_di:     mov al, 0x46
  jmp finish
fail_output_bp:     mov al, 0x47
  jmp finish
fail_e820_segments: mov al, 0x22
  jmp finish
fail_e820_flags:    mov al, 0x23
  jmp finish
fail_legacy:        mov al, 0x24
  jmp finish
fail_fallback:      mov al, 0x25
  jmp finish
fail_input_eax:         mov al, 0x31
  jmp finish
fail_input_ebx:         mov al, 0x32
  jmp finish
fail_input_ecx:         mov al, 0x33
  jmp finish
fail_input_edx:         mov al, 0x34
  jmp finish
fail_input_ax:          mov al, 0x35
  jmp finish
fail_input_segments:    mov al, 0x36
  jmp finish
fail_input_saved_regs:  mov al, 0x37
  jmp finish
fail_input_flags:       mov al, 0x38
  jmp finish
fail_mix:               mov al, 0x39
  jmp finish
fail_chain_eax:         mov al, 0x3a
  jmp finish
fail_chain_ebx:         mov al, 0x3b
  jmp finish
fail_chain_ecx:         mov al, 0x3c
  jmp finish
fail_chain_edx:         mov al, 0x3d
  jmp finish
fail_chain_segments:    mov al, 0x3e
  jmp finish
fail_chain_saved_regs:  mov al, 0x3f
  jmp finish
fail_chain_flags:       mov al, 0x40
  jmp finish
finish:
  out 0xf4, al
  cli
  hlt
  jmp finish

section .text
cpu 386
global e820_vector
global fallback_vector
e820_vector:
  push eax
  pushf
  pop ax
  test ax, 0x0300
  jnz fail_vector_flags
  and ax, 0x0fd5
  cmp ax, (0x0c44 | FIRMWARE_CF)
  jne fail_vector_flags
  pop eax
  cmp eax, 0xa1a1e820
  jne fail_vector_eax
  cmp ebx, 0xb2b23344
  jne fail_vector_ebx
  cmp ecx, 0xc3c35566
  jne fail_vector_ecx
  cmp edx, 0x534d4150
  jne fail_vector_edx
  cmp si, 0x99aa
  jne fail_vector_si
  cmp di, 0xbbcc
  jne fail_vector_di
  cmp bp, 0xddee
  jne fail_vector_bp
  mov ax, ds
  cmp ax, 0x3000
  jne fail_vector_segments
  mov ax, es
  cmp ax, 0x4000
  jne fail_vector_segments
  mov ax, ss
  cmp ax, 0x2000
  jne fail_vector_segments

  mov eax, 0x534d4150
  mov ebx, 0xb2b2beef
  mov ecx, 0xc3c30018
  mov edx, 0xd4d4eeff
  mov si, 0x9aab
  mov di, 0xbbcd
  push bp
  mov bp, sp
  mov word [ss:bp+6], (0x0444 | FIRMWARE_CF)
  pop bp
  mov bp, 0xddf0
  push ax
  mov ax, 0x5000
  mov ds, ax
  mov ax, 0x6000
  mov es, ax
  pop ax
  iret

fail_vector_eax:      mov al, 0x31
  jmp finish
fail_vector_ebx:      mov al, 0x35
  jmp finish
fail_vector_ecx:      mov al, 0x36
  jmp finish
fail_vector_edx:      mov al, 0x37
  jmp finish
fail_vector_si:       mov al, 0x38
  jmp finish
fail_vector_di:       mov al, 0x39
  jmp finish
fail_vector_bp:       mov al, 0x3a
  jmp finish
fail_vector_segments: mov al, 0x32
  jmp finish
fail_vector_flags:    mov al, 0x33
  jmp finish

fallback_vector:
  cmp ax, 0x1234
  jne fail_fallback_vector
  cmp bx, 0x3344
  jne fail_fallback_vector
  cmp cx, 0x5566
  jne fail_fallback_vector
  cmp dx, 0x7788
  jne fail_fallback_vector
  mov ax, 0x5678
  mov bx, 0x9abc
  iret
fail_fallback_vector:
  mov al, 0x34
  jmp finish

section .data
flags_out: dw 0

section .note.GNU-stack noalloc noexec nowrite progbits
