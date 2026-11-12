.text
.globl oracle_addf
.type oracle_addf,@function
oracle_addf:
  move.l #0x40100000, -(%sp)
  move.l #0x3fc00000, -(%sp)
  jsr addf
  addq.l #8, %sp
  subq.l #4, %sp
  fmove.s %fp0, (%sp)
  move.l (%sp)+, %d0
  cmp.l #0x40700000, %d0
  beq .Lok
  moveq #1, %d0
  rts
.Lok:
  moveq #0, %d0
  rts
.globl oracle_identity
.type oracle_identity,@function
oracle_identity:
  fmove.d 4(%sp), %fp0
  rts
.section .note.GNU-stack,"",%progbits
