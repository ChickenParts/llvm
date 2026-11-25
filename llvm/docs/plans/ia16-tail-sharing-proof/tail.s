.code16
.section .text.kernel.core.tail,"ax",@progbits
.globl tail
tail:
  leaw -8(%bp), %sp
  popw %cx
  popw %bx
  popw %si
  popw %di
  popw %bp
  retw
