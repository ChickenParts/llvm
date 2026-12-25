; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086

%define CODE_SEG 0x1000
%define STACK_SEG 0x2000
%define STACK_TOP 0x0200

section .start
global _start
extern ordinary_handler
extern loadds_handler

_start:
  cli
  mov al, 0xff
  out 0x21, al
  out 0xa1, al

  ; Install the actual compiler-generated C handlers in the real-mode IVT.
  xor ax, ax
  mov es, ax
  mov word [es:0x0180], ordinary_handler
  mov word [es:0x0182], CODE_SEG
  mov word [es:0x0184], loadds_handler
  mov word [es:0x0186], CODE_SEG

  mov ax, STACK_SEG
  mov ss, ax
  mov sp, STACK_TOP
  mov word [ss:STACK_TOP], 0x7a7a
  mov word [ss:0x0180], 0x6b6b

  ; The non-loadds ordinary IRET path edits AX and caller FLAGS.
  mov ax, 0x3000
  mov ds, ax
  mov ax, 0x4000
  mov es, ax
  mov bx, 0xb600
  mov cx, 0xc600
  mov dx, 0xd600
  mov si, 0xe600
  mov di, 0xf600
  mov bp, 0x1600
  mov ax, 0x0002
  push ax
  popf
  mov ax, 0x6000
  int 0x60
after_normal_60:
  pushf
  pop word [cs:observed_flags]
  cli
  cld
  cmp ax, 0xa600
  jne fail_normal
  cmp bx, 0xb600
  jne fail_normal
  cmp cx, 0xc600
  jne fail_normal
  cmp dx, 0xd600
  jne fail_normal
  cmp si, 0xe600
  jne fail_normal
  cmp di, 0xf600
  jne fail_normal
  cmp bp, 0x1600
  jne fail_normal
  mov ax, ds
  cmp ax, 0x3000
  jne fail_normal
  mov ax, es
  cmp ax, 0x4000
  jne fail_normal
  cmp sp, STACK_TOP
  jne fail_stack
  test word [cs:observed_flags], 1
  jz fail_normal

  ; Chain through the old handler while its hardware IRET frame remains live.
  call seed_common
  mov word [cs:expected_outer_ip], after_tail_60
  mov ax, 0x0600             ; IF=1, DF=1, CF=0; TF=0.
  push ax
  popf
  mov ax, 0x6002
  int 0x60
after_tail_60:
  pushf
  pop word [cs:observed_flags]
  cli
  cld
  cmp ax, 0xb602
  jne fail_outer
  cmp bx, 0xb602
  jne fail_outer
  cmp cx, 0xc602
  jne fail_outer
  cmp dx, 0xd602
  jne fail_outer
  cmp si, 0xe602
  jne fail_outer
  cmp di, 0xf602
  jne fail_outer
  cmp bp, 0x1602
  jne fail_outer
  mov ax, ds
  cmp ax, 0x3500
  jne fail_outer
  mov ax, es
  cmp ax, 0x4500
  jne fail_outer
  cmp sp, STACK_TOP
  jne fail_stack
  mov ax, [cs:observed_flags]
  and ax, 0x0601
  cmp ax, 0x0601
  jne fail_outer

  ; The loadds handler repeats both IRET and nested tailchain paths.
  mov ax, 0x3000
  mov ds, ax
  mov ax, 0x4000
  mov es, ax
  mov bx, 0xb610
  mov cx, 0xc610
  mov dx, 0xd610
  mov si, 0xe610
  mov di, 0xf610
  mov bp, 0x1610
  mov ax, 0x0002
  push ax
  popf
  mov ax, 0x6100
  int 0x61
after_normal_61:
  pushf
  pop word [cs:observed_flags]
  cli
  cld
  cmp ax, 0xa610
  jne fail_loadds
  cmp bx, 0xb610
  jne fail_loadds
  cmp cx, 0xc610
  jne fail_loadds
  cmp dx, 0xd610
  jne fail_loadds
  cmp si, 0xe610
  jne fail_loadds
  cmp di, 0xf610
  jne fail_loadds
  cmp bp, 0x1610
  jne fail_loadds
  mov ax, ds
  cmp ax, 0x3000
  jne fail_loadds
  mov ax, es
  cmp ax, 0x4000
  jne fail_loadds
  cmp sp, STACK_TOP
  jne fail_stack
  test word [cs:observed_flags], 1
  jz fail_loadds

  call seed_common
  mov bx, 0xb612
  mov cx, 0xc612
  mov dx, 0xd612
  mov si, 0xe612
  mov di, 0xf612
  mov bp, 0x1612
  mov word [cs:expected_outer_ip], after_tail_61
  mov ax, 0x0600
  push ax
  popf
  mov ax, 0x6102
  int 0x61
after_tail_61:
  pushf
  pop word [cs:observed_flags]
  cli
  cld
  cmp ax, 0xb612
  jne fail_outer
  cmp bx, 0xb612
  jne fail_outer
  cmp cx, 0xc612
  jne fail_outer
  cmp dx, 0xd612
  jne fail_outer
  cmp si, 0xe612
  jne fail_outer
  cmp di, 0xf612
  jne fail_outer
  cmp bp, 0x1612
  jne fail_outer
  mov ax, ds
  cmp ax, 0x3510
  jne fail_outer
  mov ax, es
  cmp ax, 0x4510
  jne fail_outer
  cmp sp, STACK_TOP
  jne fail_stack
  mov ax, [cs:observed_flags]
  and ax, 0x0601
  cmp ax, 0x0601
  jne fail_outer
  cmp word [ss:0x0180], 0x6b6b
  jne fail_stack
  cmp word [ss:STACK_TOP], 0x7a7a
  jne fail_stack

  mov ax, cs
  mov ds, ax
  mov si, pass_message
  mov dx, 0x00e9
  cld
  call debug_string
  mov al, 0x10
  out 0xf4, al
hang:
  cli
  hlt
  jmp hang

seed_common:
  mov ax, 0x3000
  mov ds, ax
  mov ax, 0x4000
  mov es, ax
  mov bx, 0xb602
  mov cx, 0xc602
  mov dx, 0xd602
  mov si, 0xe602
  mov di, 0xf602
  mov bp, 0x1602
  ret

debug_string:
  lodsb
  test al, al
  jz .done
  out dx, al
  jmp debug_string
.done:
  ret

fail_normal:
  mov al, '1'
  out 0xe9, al
  mov al, 0x21
  jmp fail
fail_outer:
  mov al, '2'
  out 0xe9, al
  mov al, 0x22
  jmp fail
fail_nested:
  mov al, '3'
  out 0xe9, al
  mov al, 0x23
  jmp fail
fail_loadds:
  mov al, '4'
  out 0xe9, al
  mov al, 0x24
  jmp fail
fail_stack:
  mov al, '5'
  out 0xe9, al
  mov al, 0x25
fail:
  out 0xf4, al
  jmp hang

section .old60
align 2
global old60
old60:
  mov byte [cs:active_vector], 0x60
  mov byte [cs:entry_code], 'O'
  jmp old_common

section .nested60
align 2
nested60_vector:
  mov byte [cs:active_vector], 0x60
  mov byte [cs:entry_code], 'N'
  jmp old_common

section .old61
align 2
global old61
old61:
  mov byte [cs:active_vector], 0x61
  mov byte [cs:entry_code], 'P'
  jmp old_common

section .nested61
align 2
nested61_vector:
  mov byte [cs:active_vector], 0x61
  mov byte [cs:entry_code], 'Q'
  jmp old_common

section .old_common
old_common:
  pushf
  pop word [cs:target_flags]
  cmp byte [cs:target_depth], 1
  je nested_target

  ; No pushes are live at this boundary.  Capture current FLAGS while keeping
  ; the caller's original IRET frame exactly at SS:SP.
  cmp sp, 0x01fa
  jne fail_stack
  cmp byte [cs:active_vector], 0x60
  jne .check_ax61
  cmp byte [cs:entry_code], 'O'
  jne fail_outer
  cmp ax, 0xa602
  jne fail_outer
  cmp bp, 0x1602
  jne fail_outer
  jmp .check_frame
.check_ax61:
  cmp byte [cs:entry_code], 'P'
  jne fail_outer
  cmp ax, 0xa612
  jne fail_outer
  cmp bp, 0x1612
  jne fail_outer
.check_frame:
  mov bp, sp
  mov ax, [ss:bp]
  cmp ax, [cs:expected_outer_ip]
  jne fail_outer
  mov ax, [ss:bp+2]
  cmp ax, CODE_SEG
  jne fail_outer
  mov ax, [ss:bp+4]
  and ax, 0x0701
  cmp ax, 0x0600
  jne fail_outer
  mov ax, [cs:target_flags]
  and ax, 0x0701
  cmp ax, 0x0400
  jne fail_outer

  cmp byte [cs:active_vector], 0x60
  jne .outer61
  cmp bx, 0xb602
  jne fail_outer
  cmp cx, 0xc602
  jne fail_outer
  cmp dx, 0xd602
  jne fail_outer
  cmp si, 0xe602
  jne fail_outer
  cmp di, 0xf602
  jne fail_outer
  mov ax, ds
  cmp ax, 0x3000
  jne fail_outer
  mov ax, es
  cmp ax, 0x4000
  jne fail_outer
  mov ax, 0x3300
  mov ds, ax
  mov ax, 0x4300
  mov es, ax
  mov ax, 0x6003
  jmp .do_nested

.outer61:
  cmp bx, 0xb612
  jne fail_outer
  cmp cx, 0xc612
  jne fail_outer
  cmp dx, 0xd612
  jne fail_outer
  cmp si, 0xe612
  jne fail_outer
  cmp di, 0xf612
  jne fail_outer
  mov ax, ds
  cmp ax, 0x3000
  jne fail_outer
  mov ax, es
  cmp ax, 0x4000
  jne fail_outer
  mov ax, 0x3310
  mov ds, ax
  mov ax, 0x4310
  mov es, ax
  mov ax, 0x6103

.do_nested:
  mov byte [cs:target_depth], 1
  mov bx, 0x1113
  mov cx, 0x2223
  mov dx, 0x3333
  mov si, 0x4443
  mov di, 0x5553
  mov bp, 0x6663
  cmp byte [cs:active_vector], 0x60
  jne prepare_nested61
  mov ax, 0x0600
  push ax
  popf
  sti
  mov ax, 0x6003
  int 0x60
nested_return60:
  jmp nested_return_common
prepare_nested61:
  mov ax, 0x0600
  push ax
  popf
  sti
  mov ax, 0x6103
  int 0x61
after_nested61:
  jmp nested_return_common

nested_return_common:
  cli
  cmp sp, 0x01fa
  jne fail_stack
  cmp byte [cs:target_depth], 1
  jne fail_nested
  cmp byte [cs:active_vector], 0x60
  jne nested_return61
  cmp ax, 0xa603
  jne fail_nested
  cmp bx, 0xb603
  jne fail_nested
  cmp cx, 0xc603
  jne fail_nested
  cmp dx, 0xd603
  jne fail_nested
  cmp si, 0xe603
  jne fail_nested
  cmp di, 0xf603
  jne fail_nested
  cmp bp, 0x1603
  jne fail_nested
  jmp outer_return
nested_return61:
  cmp ax, 0xa613
  jne fail_nested
  cmp bx, 0xb613
  jne fail_nested
  cmp cx, 0xc613
  jne fail_nested
  cmp dx, 0xd613
  jne fail_nested
  cmp si, 0xe613
  jne fail_nested
  cmp di, 0xf613
  jne fail_nested
  cmp bp, 0x1613
  jne fail_nested

outer_return:
  mov byte [cs:target_depth], 0
  mov bp, sp
  or word [ss:bp+4], 1
  cmp byte [cs:active_vector], 0x60
  jne return61
  mov ax, 0x3500
  mov ds, ax
  mov ax, 0x4500
  mov es, ax
  mov ax, 0xb602
  mov bx, 0xb602
  mov cx, 0xc602
  mov dx, 0xd602
  mov si, 0xe602
  mov di, 0xf602
  mov bp, 0x1602
  iret
return61:
  mov ax, 0x3510
  mov ds, ax
  mov ax, 0x4510
  mov es, ax
  mov ax, 0xb612
  mov bx, 0xb612
  mov cx, 0xc612
  mov dx, 0xd612
  mov si, 0xe612
  mov di, 0xf612
  mov bp, 0x1612
  iret

nested_target:
  cmp sp, 0x01f4
  jne fail_stack
  cmp byte [cs:active_vector], 0x60
  jne .nested61
  cmp byte [cs:entry_code], 'N'
  jne fail_nested
  cmp ax, 0xa603
  jne fail_nested
  cmp bp, 0x1603
  jne fail_nested
  mov bp, sp
  cmp word [ss:bp], nested_return60
  jne fail_nested
  cmp bx, 0xb603
  jne fail_nested
  cmp cx, 0xc603
  jne fail_nested
  cmp dx, 0xd603
  jne fail_nested
  cmp si, 0xe603
  jne fail_nested
  cmp di, 0xf603
  jne fail_nested
  jmp .nested_checked
.nested61:
  cmp byte [cs:entry_code], 'Q'
  jne fail_nested
  cmp ax, 0xa613
  jne fail_nested
  cmp bp, 0x1613
  jne fail_nested
  mov bp, sp
  cmp word [ss:bp], after_nested61
  jne fail_nested
  cmp bx, 0xb613
  jne fail_nested
  cmp cx, 0xc613
  jne fail_nested
  cmp dx, 0xd613
  jne fail_nested
  cmp si, 0xe613
  jne fail_nested
  cmp di, 0xf613
  jne fail_nested
.nested_checked:
  cmp byte [cs:active_vector], 0x60
  jne .nested_ds61
  mov ax, ds
  cmp ax, 0x3300
  jne fail_nested
  mov ax, es
  cmp ax, 0x4300
  jne fail_nested
  jmp .check_nested_flags
.nested_ds61:
  mov ax, ds
  cmp ax, 0x3310
  jne fail_nested
  mov ax, es
  cmp ax, 0x4310
  jne fail_nested
.check_nested_flags:
  mov ax, [cs:target_flags]
  and ax, 0x0701
  cmp ax, 0x0400
  jne fail_nested
  mov bp, sp
  mov ax, [ss:bp+2]
  cmp ax, CODE_SEG
  jne fail_nested
  mov ax, [ss:bp+4]
  and ax, 0x0701
  cmp ax, 0x0600
  jne fail_nested
  or word [ss:bp+4], 1
  cmp byte [cs:active_vector], 0x60
  jne nested_output61
  mov ax, 0xa603
  mov bx, 0xb603
  mov cx, 0xc603
  mov dx, 0xd603
  mov si, 0xe603
  mov di, 0xf603
  mov bp, 0x1603
  iret
nested_output61:
  mov ax, 0xa613
  mov bx, 0xb613
  mov cx, 0xc613
  mov dx, 0xd613
  mov si, 0xe613
  mov di, 0xf613
  mov bp, 0x1613
  iret

section .data
active_vector: db 0
entry_code: db 0
target_depth: db 0
target_flags: dw 0
observed_flags: dw 0
expected_outer_ip: dw 0
pass_message: db 'IA16-IRET-TAILCHAIN-PASS', 10, 0
