bits 16
cpu 8086
org 0x100

start:
        ; Keep a small parent block and a safe stack before giving memory back.
        mov     ax, cs
        cli
        mov     ss, ax
        mov     sp, 0x07f0
        sti
        mov     ds, ax
        mov     es, ax
        mov     bx, 0x0080
        mov     ah, 0x4a
        int     0x21
        jc      setup_failed

        ; Ask DOS for an impossible block to learn the largest free block.
        mov     bx, 0xffff
        mov     ah, 0x48
        int     0x21
        jc      .have_maximum
        jmp     setup_failed
.have_maximum:
        cmp     bx, 0x0600             ; Leave about 24 KB for the MZ child.
        jbe     setup_failed
        sub     bx, 0x0600
        mov     ah, 0x48
        int     0x21
        jc      setup_failed
        mov     [filler_segment], ax

        mov     word [exec_parameters], 0
        mov     word [exec_parameters + 2], command_tail
        mov     ax, cs
        mov     [exec_parameters + 4], ax
        mov     word [exec_parameters + 6], 0x005c
        mov     [exec_parameters + 8], ax
        mov     word [exec_parameters + 10], 0x006c
        mov     [exec_parameters + 12], ax

        mov     dx, mz_name
        mov     bx, exec_parameters
        mov     es, ax
        mov     ax, 0x4b00
        int     0x21
        jnc     .child_started
        mov     ax, cs
        mov     ds, ax
        mov     es, ax
        jmp     exec_failed

.child_started:
        mov     ax, cs
        mov     ds, ax
        mov     es, ax
        mov     ah, 0x4d
        int     0x21
        mov     bx, ax                   ; AH=termination type, AL=exit code.
        mov     ax, cs
        mov     ds, ax
        mov     es, ax
        or      bh, bh
        jnz     child_failed
        or      bl, bl
        jnz     child_failed
        mov     si, pass_message
        call    print_message
        mov     al, 0x10
        jmp     debug_exit

setup_failed:
        mov     si, setup_message
        call    print_message
        mov     al, 0x13
        jmp     debug_exit
exec_failed:
        mov     si, exec_message
        call    print_message
        mov     al, 0x12
        jmp     debug_exit
child_failed:
        mov     si, child_message
        call    print_message
        mov     al, 0x11
debug_exit:
        mov     dx, 0x00e9
        out     dx, al
        mov     dx, 0x00f4
        out     dx, al
        hlt
        jmp     $-1

print_message:
        lodsb
        test    al, al
        jz      .done
        mov     dx, 0x00e9
        out     dx, al
        jmp     print_message
.done:
        ret

mz_name:        db 'MZTEST.EXE', 0
command_tail:   db 0, 0x0d
pass_message:   db 'PASS', 0x0d, 0x0a, 0
setup_message:  db 'SETUPFAIL', 0x0d, 0x0a, 0
exec_message:   db 'EXECFAIL', 0x0d, 0x0a, 0
child_message:  db 'CHILDFAIL', 0x0d, 0x0a, 0

exec_parameters:
        dw 0                           ; Inherit parent environment.
        dw command_tail, 0             ; Command tail far pointer.
        dw 0x005c, 0                   ; Parent PSP FCB 1 far pointer.
        dw 0x006c, 0                   ; Parent PSP FCB 2 far pointer.
filler_segment: dw 0
