.code16
.section .text.kernel.core.b,"ax",@progbits
.globl b
b:
  nop
  .byte 0xe9
  .word tail - . - 2
