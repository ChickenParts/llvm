.text
.globl take_double
.type take_double,@function
take_double:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  fmove.l %fpsr, %d0
  move.l %d0, int_double_call_status
  move.l 4(%sp), %d0
  move.l %d0, int_double_call_bits
  move.l 8(%sp), %d0
  move.l %d0, int_double_call_bits+4
  addq.l #1, int_double_calls
  rts
  .cfi_endproc
.size take_double, .-take_double

.globl observe_double_return
.type observe_double_return,@function
observe_double_return:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #4, %sp
  .cfi_adjust_cfa_offset 4
  move.l 8(%sp), 0(%sp)
  jsr (raw_double_return@PLT,%pc)
  move.l 12(%sp), %a0
  fmovem.x %fp0, (%a0)
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  adda.l #4, %sp
  .cfi_adjust_cfa_offset -4
  rts
  .cfi_endproc
.size observe_double_return, .-observe_double_return
.section .note.GNU-stack,"",@progbits
