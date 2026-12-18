; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 386
section .start
global _start
extern monitor_start

_start:
    cli
    mov ax, cs
    mov ds, ax
    lgdt [bootstrap_gdtr - $$]
    mov eax, cr0
    or al, 1
    mov cr0, eax
    jmp dword 0x08:protected_start

align 8
bootstrap_gdt:
    dq 0, 0x00cf9a000000ffff, 0x00cf92000000ffff
bootstrap_gdtr:
    dw $ - bootstrap_gdt - 1
    dd bootstrap_gdt

bits 32
protected_start:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov esp, 0x9cff0
    cld
    call monitor_start
    ud2

; Independent 16-bit oracle. The monitor itself enters and handles V86 from C.
bits 16
section .v86 progbits alloc exec nowrite align=16
global v86_entry, v86_cli, v86_out, v86_done, v86_irq_seen
v86_entry:
    cmp esi, 0x98761234
    jne v86_wrong
v86_cli:
    cli
    cmp eax, 0x1234abcd
    jne v86_wrong
v86_out:
    out 0xe9, al
%ifdef SHARED_V86
    mov eax, [fs:0x1000]
    cmp eax, 0xaabbccdd
    jne v86_wrong
%endif
.spin:
    cmp byte [cs:v86_irq_seen - $$ + 0x1000], 1
    jne .spin
    cmp ebx, 0xf00dbeef
    jne v86_wrong
v86_done:
    int 0x66
    jmp v86_done
v86_wrong:
    int 0x65
    jmp v86_wrong
v86_irq_seen: db 0
