; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 386
section .start
global _start
extern witness

_start:
    cli
    mov ax, cs
    mov ds, ax
    mov es, ax
    mov ax, 0x2000
    mov ss, ax
    mov sp, 0x8000
    cld

    mov word [ss:0xfffc], 0x4567
    mov word [ss:0xfffe], 0x5678
    mov word [ss:0x0000], 0x1234
    mov word [ss:0x0002], 0x7654
    call witness
    test ax, ax
    jnz failure

    cmp word [ss:0xfffc], 0x4567
    jne failure
    cmp word [ss:0xfffe], 0xc3d4
    jne failure
    cmp word [ss:0x0000], 0xa1b2
    jne failure
    cmp word [ss:0x0002], 0x7654
    jne failure
    mov si, pass_message
    xor bx, bx
    jmp report
failure:
    mov si, fail_message
    mov bx, 1
report:
    lodsb
    test al, al
    jz done
    out 0xe9, al
    jmp report
done:
    mov ax, bx
    out 0xf4, al
halt:
    hlt
    jmp halt

pass_message: db 'SEGMENTED_DWORD_PASS', 10, 0
fail_message: db 'SEGMENTED_DWORD_FAIL', 10, 0
