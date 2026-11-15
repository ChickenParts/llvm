.text
.macro FRAME
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
.endm
.globl sign_take32
.type sign_take32,@function
sign_take32:
  FRAME
  fmove.l %fpsr, %d0
  move.l %d0, sign_seen_status
  clr.l sign_seen_bits
  move.l 4(%sp), %d0
  move.l %d0, sign_seen_bits+4
  addq.l #1, sign_calls
  rts
  .cfi_endproc
.size sign_take32, .-sign_take32
.globl sign_take64
.type sign_take64,@function
sign_take64:
  FRAME
  fmove.l %fpsr, %d0
  move.l %d0, sign_seen_status
  move.l 4(%sp), %d0
  move.l %d0, sign_seen_bits
  move.l 8(%sp), %d0
  move.l %d0, sign_seen_bits+4
  addq.l #1, sign_calls
  rts
  .cfi_endproc
.size sign_take64, .-sign_take64
.macro OBSERVE name, callee
.globl \name
.type \name,@function
\name:
  FRAME
  suba.l #8, %sp
  .cfi_adjust_cfa_offset 8
  move.l 12(%sp), 0(%sp)
  move.l 16(%sp), 4(%sp)
  jsr (\callee@PLT,%pc)
  move.l 20(%sp), %a0
  fmovem.x %fp0, (%a0)
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  adda.l #8, %sp
  .cfi_adjust_cfa_offset -8
  rts
  .cfi_endproc
.size \name, .-\name
.endm
OBSERVE observe_quiet32, sign_quiet_return32
OBSERVE observe_quiet64, sign_quiet_return64
OBSERVE observe_quiet_nan64, sign_quiet_nan64
.section .note.GNU-stack,"",@progbits
