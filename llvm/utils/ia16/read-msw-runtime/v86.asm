; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 386

section .start
global _start
extern read_pe

_start:
    cli
    mov ax, cs
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0xfff0
    cld
    call read_pe
    test ax, ax
    jnz real_failure

    ; This disposable guest owns the hardware interrupt masks.
    mov al, 0xff
    out 0x21, al
    out 0xa1, al
    mov al, 0x80
    out 0x70, al
    mov dword [tss + 4], 0xeff0
    mov word [tss + 8], 0x10
    mov word [tss + 102], 104
    lgdt [gdtr]
    mov eax, cr0
    or al, 1
    mov cr0, eax
    jmp 0x08:protected_entry

real_failure:
    mov al, 1
    out 0xf4, al
    hlt
    jmp $

section .text
bits 32
protected_entry:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov esp, 0xeff0
    mov ax, 0x18
    ltr ax
    lidt [idtr]

    ; Enter V86 with IOPL=0 and IF=0. Use a real-mode segment whose
    ; base equals the protected-mode fixture's code and data base.
    push dword 0x1000          ; GS
    push dword 0x1000          ; FS
    push dword 0x1000          ; DS
    push dword 0x1000          ; ES
    push dword 0x1000          ; SS
    push dword 0xdff0          ; ESP
    push dword 0x00020002      ; VM, bit 1
    push dword 0x1000          ; CS
    push dword v86_entry
    iretd

gp_entry:
    ; The final I/O intentionally faults at IOPL=0. Any earlier #GP,
    ; including one at SMSW, has a different saved EIP.
    cmp dword [esp], 0
    jne unexpected_fault
    cmp dword [esp + 4], v86_done
    jne unexpected_fault
    cmp dword [esp + 8], 0x1000
    jne unexpected_fault
    test dword [esp + 12], 0x00020000
    jz unexpected_fault
    ; Preserve AL: 0 if V86 saw PE set, 2 if it saw PE clear.
    out 0xf4, al
    hlt
    jmp $

unexpected_fault:
    mov al, 0x7f
    out 0xf4, al
    hlt
    jmp $

bits 16
v86_entry:
    call read_pe
    cmp ax, 1
    mov al, 2
    jne v86_done
    xor al, al
v86_done:
    out 0xf4, al
    hlt
    jmp $

section .data
align 8
gdt:
    dq 0
    dw 0xffff, 0
    db 0x01, 0x9a, 0x40, 0
    dw 0xffff, 0
    db 0x01, 0x92, 0x40, 0
    dw 103, tss
    db 0x01, 0x89, 0, 0
gdt_end:
gdtr:
    dw gdt_end - gdt - 1
    dd 0x10000 + gdt

align 8
idt:
%assign vector 0
%rep 32
%if vector = 13
    dw gp_entry
%else
    dw unexpected_fault
%endif
    dw 0x08, 0x8e00, 0
    %assign vector vector + 1
%endrep
idt_end:
idtr:
    dw idt_end - idt - 1
    dd 0x10000 + idt

section .bss
align 4
tss:
    resb 104
