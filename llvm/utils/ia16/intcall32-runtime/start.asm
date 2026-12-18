; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
section .start
global _start
extern intcall32_main
extern intcall32_vector
extern intcall32_vector_clear

_start:
  cli
  mov al, 0xff
  out 0x21, al
  out 0xa1, al
  mov ax, 0x2000
  mov ss, ax
  mov sp, 0xff00

  ; Run C with its data segment set to the loaded image while the stack lives
  ; in a separate segment. The frame points at DS data and the builtin's
  ; private staging image must remain SS-relative.
  push cs
  pop ds
  mov ax, 0x4000
  mov es, ax

  xor ax, ax
  mov es, ax
  mov word [es:0x180], intcall32_vector
  mov ax, cs
  mov word [es:0x182], ax
  mov word [es:0x184], intcall32_vector_clear
  mov word [es:0x186], ax
  mov word [es:0x188], intcall32_vector_full
  mov word [es:0x18a], ax
  push cs
  pop ds
  mov ax, 0x4000
  mov es, ax
  sti

%ifdef FAR_CODE
  push cs
  call near intcall32_main
%else
  call near intcall32_main
%endif
  test ax, ax
  jnz .failed
  mov al, 0x10
  jmp .exit
.failed:
  ; Preserve the C return code in the QEMU debug-exit value so failed
  ; assertions remain distinguishable in headless runs.
  out 0xf4, al
.exit:
  out 0xf4, al
  cli
  hlt
  jmp .exit

section .text
cpu 386
global intcall32_vector
global intcall32_vector_clear
intcall32_vector:
  ; Check every full-width input and each word/segment input. AX is overwritten
  ; with a failure marker on mismatch; the C oracle then reports the failure.
  cmp eax, 0xa1a1e820
  jne .bad_input
  cmp ebx, 0xb2b20000
  jne .bad_input
  cmp ecx, 0xc3c35566
  jne .bad_input
  cmp edx, 0xd4d4534d
  jne .bad_input
  cmp si, 0x99aa
  jne .bad_input
  cmp di, 0xbbcc
  jne .bad_input
  cmp bp, 0xddee
  jne .bad_input
  mov ax, ds
  cmp ax, 0x3000
  jne .bad_input
  mov ax, es
  cmp ax, 0x4000
  jne .bad_input
  mov eax, 0x534d4150
  jmp .outputs
.bad_input:
  mov eax, 0xbad00001
.outputs:
  ; Change the saved IRET flags, not the live handler FLAGS. The caller must
  ; capture both CF and DF into the result record, then clear DF for C.
  push bp
  mov bp, sp
  or word [ss:bp+6], 0x0401
  pop bp
  push cs
  pop ds
  push cs
  pop es
  mov ebx, 0xb2b2beef
  mov ecx, 0xc3c30018
  mov edx, 0xd4d4eeff
  mov si, 0x9aab
  mov di, 0xbbcd
  mov bp, 0xddf0
  iret

intcall32_vector_clear:
  cmp eax, 0xa2a2e820
  jne .bad_input
  cmp ebx, 0xb2b2beef
  jne .bad_input
  cmp ecx, 0xc3c35566
  jne .bad_input
  cmp edx, 0xd4d4534d
  jne .bad_input
  cmp si, 0x99ab
  jne .bad_input
  cmp di, 0xbbcd
  jne .bad_input
  cmp bp, 0xddef
  jne .bad_input
  mov ax, ds
  cmp ax, 0x3000
  jne .bad_input
  mov ax, es
  cmp ax, 0x4000
  jne .bad_input
  mov eax, 0x534d4150
  jmp .outputs
.bad_input:
  mov eax, 0xbad00002
.outputs:
  push bp
  mov bp, sp
  and word [ss:bp+6], 0xfffe
  or word [ss:bp+6], 0x0400
  pop bp
  push cs
  pop ds
  push cs
  pop es
  mov ebx, 0xb2b20000
  mov ecx, 0xc3c30018
  mov edx, 0xd4d4eeff
  mov si, 0x9aab
  mov di, 0xbbcd
  mov bp, 0xddf0
  iret

intcall32_vector_full:
  cmp eax, 0x11223344
  jne .bad_input
  cmp ebx, 0x22334455
  jne .bad_input
  cmp ecx, 0x33445566
  jne .bad_input
  cmp edx, 0x44556677
  jne .bad_input
  cmp esi, 0x55667788
  jne .bad_input
  cmp edi, 0x66778899
  jne .bad_input
  cmp ebp, 0x778899aa
  jne .bad_input
  mov ax, ds
  cmp ax, 0x3000
  jne .bad_input
  mov ax, es
  cmp ax, 0x4000
  jne .bad_input
  mov ax, fs
  cmp ax, 0x5000
  jne .bad_input
  mov ax, gs
  cmp ax, 0x6000
  jne .bad_input
  push bp
  mov bp, sp
  or word [ss:bp+6], 0x0401
  pop bp
  mov ax, 0x1100
  mov ds, ax
  mov ax, 0x2200
  mov es, ax
  mov ax, 0x3300
  mov fs, ax
  mov ax, 0x4400
  mov gs, ax
  mov eax, 0x87654321
  mov ebx, 0x76543210
  mov ecx, 0x65432109
  mov edx, 0x54321098
  mov esi, 0x43210987
  mov edi, 0x32109876
  mov ebp, 0x21098765
  iret
.bad_input:
  mov eax, 0xbad00003
  iret
