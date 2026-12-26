bits 32
section .text

global witness_exit
witness_exit:
    mov dx, 0x00f4
    out dx, eax
.hang:
    cli
    hlt
    jmp .hang
