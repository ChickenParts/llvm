bits 16
cpu 8086
org 0x100

        mov     dx, 0x00e9
        mov     si, message
.print:
        lodsb
        test    al, al
        jz      .exit
        out     dx, al
        jmp     .print
.exit:
        mov     dx, 0x00f4
        mov     al, 0x1f
        out     dx, al
        hlt
        jmp     .exit
message: db 'AUTOEXEC-FALLBACK', 0x0d, 0x0a, 0
