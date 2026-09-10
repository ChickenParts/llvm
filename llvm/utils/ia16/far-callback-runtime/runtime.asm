bits 16
cpu 8086

section .start
global _start
extern callback
extern callback_near_data

_start:
    cli

    ; Make the callback's incoming stack and segments visibly foreign to its
    ; code segment. The code and callback data are loaded at CS=1000.
    mov ax, 0x2000
    mov ss, ax
    mov sp, 0xff00
    mov ax, 0x3000
    mov ds, ax
    mov ax, 0x4000
    mov es, ax

    ; The callback data lives in CS=1000. With DS=3000 this writes the
    ; foreign slot at the same offset, proving that ia16_loadds changes the
    ; near C access to CS before callback_near_data is read.
    mov word [callback_near_data], 0xdead
    mov word [ss:0xfe00], 0xa55a
    mov word [ss:0xff00], 0x5aa5
    mov word [cs:resume_marker], 0
    mov ax, cs
    mov word [cs:callback_far_ptr + 2], ax

    ; Seed all values before setting DF. The callback is required to clear DF
    ; before it calls the near helper and leaves it clear on RETF.
    mov ax, 0x1122
    mov bx, 0x3344
    mov cx, 0x5566
    mov dx, 0x7788
    mov si, 0x99aa
    mov di, 0xbbcc
    mov bp, 0xddee
    std

    call far [cs:callback_far_ptr]

after_callback:
    ; Reaching this label proves the far return consumed exactly the CALL FAR
    ; return IP:CS pair. The CS check below distinguishes the continuation
    ; from a return into a segment alias.
    mov word [cs:resume_marker], 0xc0de

    ; Edited callback outputs: ES, DI, and CX.
    cmp cx, 0x9abc
    jne fail_regs
    cmp di, 0x5678
    jne fail_regs
    cmp ax, 0x1122
    jne fail_regs
    mov ax, es
    cmp ax, 0x1234
    jne fail_segments

    ; All remaining GPRs and the incoming stack/data state must survive.
    cmp bx, 0x3344
    jne fail_regs
    cmp dx, 0x7788
    jne fail_regs
    cmp si, 0x99aa
    jne fail_regs
    cmp bp, 0xddee
    jne fail_regs
    cmp sp, 0xff00
    jne fail_stack

    mov ax, cs
    cmp ax, 0x1000
    jne fail_continuation
    mov ax, ss
    cmp ax, 0x2000
    jne fail_segments
    mov ax, ds
    cmp ax, 0x3000
    jne fail_segments
    cmp word [callback_near_data], 0xdead
    jne fail_data
    cmp word [cs:callback_near_data], 0x1357
    jne fail_data

    cmp word [ss:0xfe00], 0xa55a
    jne fail_stack
    cmp word [ss:0xff00], 0x5aa5
    jne fail_stack
    cmp word [cs:resume_marker], 0xc0de
    jne fail_continuation

    ; PUSHF/POP AX is safe after every register check. RETF does not restore
    ; FLAGS, but the callback contract guarantees that DF is clear.
    pushf
    pop ax
    test ax, 0x0400
    jnz fail_flags

    mov al, 0x10
    out 0xf4, al
    cli
    hlt
    jmp $

fail_regs:
    mov al, 0x21
    jmp fail
fail_segments:
    mov al, 0x22
    jmp fail
fail_stack:
    mov al, 0x23
    jmp fail
fail_flags:
    mov al, 0x24
    jmp fail
fail_continuation:
    mov al, 0x25
    jmp fail
fail_data:
    mov al, 0x26

fail:
    out 0xf4, al
    cli
    hlt
    jmp fail

section .data
callback_far_ptr:
    dw callback
    dw 0
resume_marker:
    dw 0
