.code16
.section .text.kernel.core.a,"ax",@progbits
.globl a
a:
  nop
  .byte 0xe9
  .word tail - . - 2
.section .text.kernel.core.dead,"ax",@progbits
.globl dead
dead:
  .byte 0xe9
  .word unused_tail - . - 2
.section .text.kernel.core.unused_tail,"ax",@progbits
unused_tail:
  popw %di
  popw %bp
  retw
