bits 16
%ifdef TEST_CALL_ON_STACK_IF_CLEAR
%define TEST_CALL_ON_STACK 1
%endif
%ifdef TEST_PRIVATE_STACK
%define TEST_OWNED_STACK 1
%endif
%ifdef TEST_CALL_ON_STACK
%define TEST_OWNED_STACK 1
%endif
cpu 8086

section .start
global _start
extern callback
extern callback_near_data
%ifdef TEST_OWNED_STACK
extern private_guard_lo, private_guard_hi
%ifdef TEST_PRIVATE_STACK
extern nested_depth
%endif
%endif

_start:
    cli

    ; Make the callback's incoming stack and segments visibly foreign to its
    ; code segment. The code and callback data are loaded at CS=1000.
%ifdef TEST_SAME_SEGMENT_FOREIGN
    mov ax, cs
%else
    mov ax, 0x2000
%endif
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
%ifdef TEST_OWNED_STACK
%ifdef TEST_PRIVATE_STACK
    mov byte [cs:nested_depth], 0
%endif
    mov word [cs:private_guard_lo], 0xa55a
    mov word [cs:private_guard_hi], 0x5aa5
%endif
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
%ifdef TEST_SAME_SEGMENT_FOREIGN
    cmp ax, 0x1000
%else
    cmp ax, 0x2000
%endif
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
%ifdef TEST_OWNED_STACK
    cmp word [cs:private_guard_lo], 0xa55a
    jne fail_stack
    cmp word [cs:private_guard_hi], 0x5aa5
    jne fail_stack
%endif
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

%ifdef TEST_PRIVATE_STACK
section .text
global invoke_nested
invoke_nested:
    mov ax, 0x1234
    call far [cs:callback_far_ptr]
    ret
%endif

%ifdef TEST_CALL_ON_STACK
section .text
extern stack_target
global stack_target_offset
stack_target_offset:
    mov ax, stack_target
    ret
%endif

section .data
callback_far_ptr:
    dw callback
    dw 0
resume_marker:
    dw 0
