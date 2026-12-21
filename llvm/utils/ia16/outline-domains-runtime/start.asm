; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
section .start
global _start

; A genuine far CALL exercises both IP and CS consumption by a shared RETF
; tail. The arguments and expected values are independent of the C code.
%macro CHECK 4
    %assign CASE CASE+1
    mov byte [cs:case_id], CASE
    extern %1
    %if %4 = 8
        mov ax, 0
        push ax
    %endif
    mov ax, 4
    push ax
    mov ax, 3
    push ax
    mov ax, input
    push ax
    %if %2
        call 0x1000:%1
    %else
        call %1
    %endif
    %if !%3
        add sp, %4
    %endif
    %assign x (2 ^ N)
    %assign y (3 + N)
    %assign s 0
    %assign p 1
    %rep 3
        %assign s ((s + p*x) & 0xffff)
        %assign x ((x*3 + y) & 0xffff)
        %assign p (p+1)
    %endrep
    cmp ax, ((x+4+N) & 0xffff)
    jne failed
    cmp dx, s
    jne failed
    call check_callee
%endmacro

_start:
    cli
    cld
    mov ax, 0x2000
    mov ss, ax
    mov sp, 0xff00
    push cs
    pop ds
    mov word [ss:0xff00], 0xa55a
    mov bx, 0x1357
    mov si, 0x2468
    mov di, 0x3579
    mov bp, 0x468a
    %assign CASE 0
    %assign N 1
    %rep 7
        CHECK near_%+N, 0, 0, 6
        CHECK far_%+N, 1, 0, 6
        CHECK std_%+N, 0, 1, 6
        CHECK farstd_%+N, 1, 1, 6
        CHECK implicit_%+N, 0, 0, 6
        %assign N N+1
    %endrep
    %assign N 1
    %rep 3
        CHECK std8_%+N, 0, 1, 8
        CHECK farstd8_%+N, 1, 1, 8
        CHECK farimplicit_%+N, 1, 0, 6
        %assign N N+1
    %endrep
    xor ax, ax
    out 0xf4, al
    hlt

check_callee:
    cmp sp, 0xfefe ; includes the check routine's own near return address
    jne failed
    cmp word [ss:0xff00], 0xa55a
    jne failed
    cmp bx, 0x1357
    jne failed
    cmp si, 0x2468
    jne failed
    cmp di, 0x3579
    jne failed
    cmp bp, 0x468a
    jne failed
    ret
failed:
    mov al, [cs:case_id]
    out 0xf4, al
    hlt

case_id: db 0

section .data
input: dw 2,3,0,0,values
values: dw 1,2,3
