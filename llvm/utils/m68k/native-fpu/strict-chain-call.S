.text
.globl call_chain_escape_float
.type call_chain_escape_float,@function
call_chain_escape_float:
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  jsr chain_escape_float
  adda.l #12, %sp
  fmove.l %fpsr, %d0
  move.l 20(%sp), %a0
  move.l %d0, (%a0)
  move.l 16(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_chain_escape_float, .-call_chain_escape_float
.globl call_chain_escape_double
.type call_chain_escape_double,@function
call_chain_escape_double:
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  jsr chain_escape_double
  adda.l #20, %sp
  fmove.l %fpsr, %d0
  move.l 28(%sp), %a0
  move.l %d0, (%a0)
  move.l 24(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_chain_escape_double, .-call_chain_escape_double
.section .note.GNU-stack,"",@progbits
.text
.globl call_chain_return_phi
.type call_chain_return_phi,@function
call_chain_return_phi:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr chain_return_phi
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_chain_return_phi, .-call_chain_return_phi
