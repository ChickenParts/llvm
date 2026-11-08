.code16
.section .text.csdata,"awx",@progbits
.globl code_word
code_word:
 .word 0x4321
.globl code_bytes
code_bytes:
 .byte 0x11, 0x22, 0x33, 0x44, 0x55, 0x66
