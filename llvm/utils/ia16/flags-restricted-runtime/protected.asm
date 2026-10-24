; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 386

section .start
global _start
extern flags_probe

_start:
    cli
    mov ax, cs
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0xfff0
    cld

    ; Keep firmware and PIC interrupts out of this privilege experiment.
    mov al, 0xff
    out 0x21, al
    out 0xa1, al

    ; The 32-bit TSS supplies the ring-0 stack on a CPL3 interrupt. The
    ; descriptor and all code/data segments use the payload's 64KB window.
    mov dword [tss + 4], 0x0000eff0
    mov word [tss + 8], 0x10
    mov word [tss + 102], 104

    lgdt [gdtr]
    mov eax, cr0
    or al, 1
    mov cr0, eax
    jmp 0x08:protected_entry

section .text
protected_entry:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0xeff0
    mov ax, 0x28
    ltr ax
    lidt [idtr]

    ; IRET enters 16-bit protected-mode CPL3 with IF=0, IOPL=0 and VM=0.
    push word 0x23
    push word 0xdff0
    push word 0x0002
    push word 0x1b
    push word ring3_entry
    iretw

ring3_entry:
    mov ax, 0x23
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    call flags_probe
    int 0x80
    jmp $                       ; The DPL3 gate exits through port 0xf4.

fault_entry:
    cli
    mov al, 0x7f
    out 0xf4, al
    hlt
    jmp $

int80_entry:
    cli
    out 0xf4, al                ; AL is the probe's zero or failure code.
    hlt
    jmp $

section .data
align 8
gdt:
    dq 0
    ; Ring-0 16-bit code and data; both have base 0x10000, limit 0xffff.
    dw 0xffff, 0x0000
    db 0x01, 0x9a, 0x00, 0x00
    dw 0xffff, 0x0000
    db 0x01, 0x92, 0x00, 0x00
    ; Ring-3 16-bit code and data.
    dw 0xffff, 0x0000
    db 0x01, 0xfa, 0x00, 0x00
    dw 0xffff, 0x0000
    db 0x01, 0xf2, 0x00, 0x00
    ; Available 386 32-bit TSS at base 0x10000 + tss.
    dw 103, tss
    db 0x01, 0x89, 0x00, 0x00
gdt_end:

gdtr:
    dw gdt_end - gdt - 1
    dd 0x00010000 + gdt

idtr:
    dw idt_end - idt - 1
    dd 0x00010000 + idt

align 8
idt:
%assign vector 0
%rep 256
%if vector = 0x80
    dw int80_entry, 0x08
%else
    dw fault_entry, 0x08
%endif
    db 0
%if vector = 0x80
    db 0xe6                    ; Present 16-bit interrupt gate, DPL3.
    dw 0                       ; 16-bit gate leaves the high offset word zero.
%else
    db 0x86                    ; Present 16-bit interrupt gate, DPL0.
    dw 0                       ; 16-bit gate leaves the high offset word zero.
%endif
    %assign vector vector + 1
%endrep
idt_end:

section .bss
align 4
tss:
    resb 104
