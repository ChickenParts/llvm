; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
section .start
global _start
extern stack_int_main, stack_int_nested, stack_int_abandon, stack_int_fresh
extern stack_int_ax_abandon, stack_int_ax_fresh
extern suspended
_start:
  cli
  mov al, 0xff
  out 0x21, al
  out 0xa1, al
  mov ax, 0x2000
  mov ss, ax
  mov sp, 0xff00
  mov ax, 0x1100
  mov ds, ax
  xor ax, ax
  mov es, ax
  mov word [es:0x180], handler
  mov ax, cs
  mov [es:0x182], ax
  sti
%ifdef FAR_CODE
  push cs
%endif
  call stack_int_main
  test ax, ax
  jnz fail
%ifdef FAR_CODE
  push cs
%endif
  call stack_int_abandon
  mov ax, 10
  jmp fail
abandoned_resume:
  ; hardretn consumed exactly the published native frame and caller image.
  mov ax, ss
  out 0xe9, al
  mov al, ah
  out 0xe9, al
  mov ax, sp
  out 0xe9, al
  mov al, ah
  out 0xe9, al
  mov ax, ss
  cmp ax, 0x3000
  jne bad_full_ss
  cmp sp, 0xff18
  jne bad_full_sp
  cli
  mov ax, 0x2000
  mov ss, ax
  mov sp, 0xff00
  mov ax, 0x1100
  mov ds, ax
  sti
%ifdef FAR_CODE
  push cs
%endif
  call stack_int_fresh
  test ax, ax
  jnz fail
  mov word [image+18], ax_abandoned_resume
%ifdef FAR_CODE
  push cs
%endif
  call stack_int_ax_abandon
  mov ax, 14
  jmp fail
ax_abandoned_resume:
  ; Repeat the hardretn receipt for the AX-only trampoline.
  mov ax, ss
  out 0xe9, al
  mov al, ah
  out 0xe9, al
  mov ax, sp
  out 0xe9, al
  mov al, ah
  out 0xe9, al
  mov ax, ss
  cmp ax, 0x3000
  jne bad_ax_ss
  cmp sp, 0xff18
  jne bad_ax_sp
  cli
  mov ax, 0x2000
  mov ss, ax
  mov sp, 0xff00
  mov ax, 0x1100
  mov ds, ax
  sti
%ifdef FAR_CODE
  push cs
%endif
  call stack_int_ax_fresh
  test ax, ax
  jnz fail
  mov al, 0x10
  jmp fail
bad_ax_ss:
  mov ax, 15
  jmp fail
bad_ax_sp:
  mov ax, 16
  jmp fail
bad_full_ss:
  mov ax, 12
  jmp fail
bad_full_sp:
  mov ax, 13
fail:
  out 0xf4, al
  cli
  hlt
  jmp fail

section .text
%ifdef GPR32
cpu 386
%endif
handler:
  cmp ax, 0xa111
  jne .bad_input
  cmp bx, 0xb222
  jne .bad_input
  cmp cx, 0xc333
  jne .bad_input
  cmp dx, 0xd444
  jne .bad_input
  cmp si, 0xe555
  jne .bad_input
  cmp di, 0xf666
  jne .bad_input
  cmp bp, 0x1777
  jne .bad_input
  mov ax, ds
  cmp ax, 0x4444
  jne .bad_input
  mov ax, es
  cmp ax, 0x5555
  jne .bad_input
  mov ax, 0x1100
  mov es, ax
  mov ax, ss
  cmp ax, [es:expected_ss]
  jne .bad_input
  mov bp, sp
  add bp, 6
  cmp bp, [es:expected_sp]
  jne .bad_input
  mov si, image
  mov cx, 12
.image:
  mov ax, [ss:bp]
  cmp ax, [es:si]
  jne .bad_input
  add bp, 2
  add si, 2
  loop .image
  inc word [es:observed]
  cmp word [es:phase], 2
  je .abandon
  cmp word [es:phase], 3
  je .abandon
  cmp word [es:phase], 1
  jne .outputs
  cmp word [es:expected_ss], 0x4000
  je .outputs
  ; A nested kernel entry uses the published floor, keeping the outer
  ; executable SS record alive. Both calls execute the same C builtin site.
  mov bx, ss
  mov cx, sp
  cli
  mov ax, [es:suspended]
  mov dx, [es:suspended+2]
  mov ss, ax
  mov sp, dx
  push bx
  push cx
  mov ax, 0x1100
  mov ds, ax
%ifdef FAR_CODE
  push cs
%endif
  call stack_int_nested
  cli
  pop cx
  pop bx
  mov ss, bx
  mov sp, cx
.outputs:
  ; Modify the real IRET FLAGS, then replace every exposed register.
  mov bp, sp
  or word [ss:bp+4], 0x0401
  and word [ss:bp+4], ~0x0200
  mov ax, 0x8888
  mov ds, ax
  mov ax, 0x9999
  mov es, ax
  mov ax, 0x1111
  mov bx, 0x2222
  mov cx, 0x3333
  mov dx, 0x4444
  mov si, 0x5555
  mov di, 0x6666
  mov bp, 0x7777
%ifdef GPR32
  ; Upper halves belong to the interrupted compiler context, not the public
  ; word image. They must not leak from a hostile real-mode handler.
  or eax, 0xa1a10000
  or ebx, 0xb2b20000
  or ecx, 0xc3c30000
  or edx, 0xd4d40000
  or esi, 0xe5e50000
  or edi, 0xf6f60000
  or ebp, 0xa7a70000
%endif
  iret
.bad_input:
  mov ax, 0x1100
  mov es, ax
  mov word [es:failed], 1
  jmp .outputs
.abandon:
  ; Native hardretn shape: discard the handler's IRET and nine caller
  ; register words, then IRET to the supplied original-caller frame.
  add sp, 24
  iret

section .data
global image, phase, expected_ss, expected_sp, observed, failed, nested_ok
image: dw 0x1111,0x2222,0x3333,0x4444,0x5555,0x6666,0x7777,0x8888,0x9999
       dw abandoned_resume,0x1000,0x0202
phase: dw 0
expected_ss: dw 0
expected_sp: dw 0
observed: dw 0
failed: dw 0
nested_ok: dw 0
