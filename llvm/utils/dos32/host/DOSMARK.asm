; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
org 0x100

; Send the DOS command tail to COM1 independently of the DPMI host.
start:
mov dx, 0x3fb
mov al, 0x80
out dx, al
mov dx, 0x3f8
mov al, 1
out dx, al
inc dx
xor al, al
out dx, al
mov dx, 0x3fb
mov al, 3
out dx, al
inc dx
out dx, al

xor cx, cx
mov cl, [0x80]
mov si, 0x81
cld
.trim:
    jcxz .newline
    cmp byte [si], ' '
    jne .text
    inc si
    dec cx
    jmp .trim
.text:
    lodsb
    call put_byte
    loop .text
.newline:
    mov al, 13
    call put_byte
    mov al, 10
    call put_byte
    mov ax, 0x4c00
    int 0x21

put_byte:
    mov ah, al
    mov dx, 0x3fd
.wait:
    in al, dx
    test al, 0x20
    jz .wait
    mov dx, 0x3f8
    mov al, ah
    out dx, al
    ret
