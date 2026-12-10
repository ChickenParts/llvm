; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 386

section .start
global _start
extern copy_probe

_start:
    cli
    mov ax, cs
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0xfff0
    cld
    call copy_probe
    out 0xf4, al
    hlt
    jmp $

section .text
global probe_limit_faults
global limit_fault_entry
global unexpected_fault_entry
global read_aux_segments
global set_aux_segments

read_aux_segments:
    mov ax, fs
    mov dx, gs
    ret

set_aux_segments:
    push bp
    mov bp, sp
    mov ax, [bp + 4]
    mov fs, ax
    mov ax, [bp + 6]
    mov gs, ax
    pop bp
    ret

; An independent oracle for the hidden descriptor limits. The protected
; monitor installs a 16-bit #GP gate on our current 16-bit ring-0 stack.
probe_limit_faults:
    push esi
    mov esi, 102400
    xor ax, ax
ds_touch:
    mov cl, [ds:esi]
ds_after:
es_touch:
    mov cl, [es:esi]
es_after:
    pop esi
    ret

limit_fault_entry:
    push bp
    mov bp, sp
    cmp word [bp + 2], 0       ; #GP error word for a limit violation.
    jne unexpected_fault_entry
    cmp word [bp + 4], ds_touch
    jne .es
    or al, 1
    mov word [bp + 4], ds_after
    jmp .return
.es:
    cmp word [bp + 4], es_touch
    jne unexpected_fault_entry
    or al, 2
    mov word [bp + 4], es_after
.return:
    pop bp
    add sp, 2
    iretw

unexpected_fault_entry:
    cld
    mov si, fault_message
.emit:
    cs lodsb
    test al, al
    jz .stop
    out 0xe9, al
    jmp .emit
.stop:
    mov al, 0x7f
    out 0xf4, al
    hlt
    jmp $

fault_message: db 'PM_COPY_FATAL', 10, 0
