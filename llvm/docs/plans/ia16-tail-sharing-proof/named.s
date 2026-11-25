.code16
.section .text.kernel.core,"ax",@progbits,unique,1
.globl named_a
named_a:
  .byte 0xe9
  .word named_tail - . - 2
.section .text.kernel.core,"ax",@progbits,unique,2
.globl named_b
named_b:
  .byte 0xe9
  .word named_tail - . - 2
.section .text.kernel.core,"ax",@progbits,unique,3
.globl named_tail
named_tail:
  leaw -8(%bp), %sp
  popw %cx
  popw %bx
  popw %si
  popw %di
  popw %bp
  retw
.section .text.kernel.core,"ax",@progbits,unique,4
.globl standalone
standalone:
  retw
