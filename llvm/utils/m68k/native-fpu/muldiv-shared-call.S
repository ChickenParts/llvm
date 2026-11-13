.text
.macro CALL_HELPER name, target
.globl \name
.type \name,@function
\name:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr \target
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size \name, .-\name
.endm
CALL_HELPER call_mul_precision, shared_muldf
CALL_HELPER call_div_precision, shared_divdf
.section .note.GNU-stack,"",@progbits
