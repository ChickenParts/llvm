bits 16
org 0x7c00

start:
    cli
    xor ax, ax
    mov ds, ax
    mov ss, ax
    mov sp, 0x7c00
    mov [boot_drive], dl

    mov ax, 0x1000
    mov es, ax
    xor bx, bx
    mov ah, 0x02
    mov al, PAYLOAD_SECTORS
    xor ch, ch
    mov cl, 2
    xor dh, dh
    mov dl, [boot_drive]
    int 0x13
    jc disk_error

    lgdt [gdtr_server]
    mov eax, cr0
    or eax, 1
    mov cr0, eax
    jmp dword 0x08:protected_entry

bits 32
protected_entry:
    mov ax, 0x20
    mov ss, ax
    mov esp, 0x00080000
    mov ax, 0x28
    mov ds, ax
    mov ax, 0x30
    mov es, ax
    mov ax, 0x38
    mov fs, ax
    mov ax, 0x40
    mov gs, ax

    ; The new GDT has only selectors 0x00, 0x08 and 0x10. Existing hidden
    ; segment caches remain usable, while their visible selectors are stale.
    lgdt [gdtr_client]

    mov eax, 0x11112222
    mov ebx, 0x33334444
    mov ecx, 0x55556666
    mov edx, 0x77778888
    mov esi, 0x9999aaaa
    mov edi, 0xbbbbcccc
    mov ebp, 0xddddeeee
    push dword 0x00000cd7
    popfd
    jmp far [dword 0x00010000]

bits 16
disk_error:
    mov eax, 0x20
    mov dx, 0x00f4
    o32 out dx, eax
.hang16:
    hlt
    jmp .hang16

align 8
gdt_server:
    dq 0
    dq 0x00cf9a000000ffff ; 0x08: flat 32-bit code
    dq 0x00cf92000000ffff ; 0x10: provider data
    dq 0x00cf92000000ffff ; 0x18: server data
    dq 0x00cf92000000ffff ; 0x20: server SS, left cached after GDT switch
    dq 0x00cf92000000ffff ; 0x28: server DS
    dq 0x00cf92000000ffff ; 0x30: server ES
    dq 0x00cf92000000ffff ; 0x38: server FS
    dq 0x00cf92000000ffff ; 0x40: server GS
gdt_server_end:

gdt_client:
    dq 0
    dq 0x00cf9a000000ffff ; 0x08: flat 32-bit code
    dq 0x00cf92000000ffff ; 0x10: flat 32-bit data/stack
gdt_client_end:

gdtr_server:
    dw gdt_server_end - gdt_server - 1
    dd gdt_server
gdtr_client:
    dw gdt_client_end - gdt_client - 1
    dd gdt_client
boot_drive:
    db 0

times 510 - ($ - $$) db 0
dw 0xaa55
