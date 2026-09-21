bits 16
cpu 8086
org 0x7c00

; Load the runtime after the boot sector. Sixteen sectors fit the first track
; from sector 2 through sector 17 and leave room for all three optimized
; callback images.
cli
xor ax, ax
mov ss, ax
mov sp, 0x7c00
mov ds, ax
mov es, ax

mov ax, 0x1000
mov es, ax
xor bx, bx
mov ax, 0x0210              ; AH=read sectors, AL=16
mov cx, 2                   ; cylinder 0, sector 2
xor dh, dh
int 0x13
jc boot_fail
jmp 0x1000:0

boot_fail:
mov al, 0x14
out 0xf4, al
cli
hlt
jmp boot_fail

times 510-($-$$) db 0
dw 0xaa55
