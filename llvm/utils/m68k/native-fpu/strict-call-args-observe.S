.text
.macro FRAME
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
.endm

.globl observe_call32
.type observe_call32,@function
observe_call32:
  FRAME
  fmove.l %fpsr, %d0
  move.l %d0, call_seen_status
  move.l 4(%sp), %d0
  move.l %d0, call_seen_bits
  move.l 8(%sp), %d0
  move.l %d0, call_seen_bits+4
  moveq #0, %d0
  rts
  .cfi_endproc
.size observe_call32, .-observe_call32

.globl observe_call64
.type observe_call64,@function
observe_call64:
  FRAME
  fmove.l %fpsr, %d0
  move.l %d0, call_seen_status
  move.l 4(%sp), %d0
  move.l %d0, call_seen_bits
  move.l 8(%sp), %d0
  move.l %d0, call_seen_bits+4
  move.l 12(%sp), %d0
  move.l %d0, call_seen_bits+8
  move.l 16(%sp), %d0
  move.l %d0, call_seen_bits+12
  moveq #0, %d0
  rts
  .cfi_endproc
.size observe_call64, .-observe_call64

.globl observe_call_varargs
.type observe_call_varargs,@function
observe_call_varargs:
  FRAME
  fmove.l %fpsr, %d0
  move.l %d0, call_seen_status
  move.l 4(%sp), %d0
  move.l %d0, call_seen_count
  move.l 8(%sp), %d0
  move.l %d0, call_seen_bits
  move.l 12(%sp), %d0
  move.l %d0, call_seen_bits+4
  move.l 16(%sp), %d0
  move.l %d0, call_seen_bits+8
  move.l 20(%sp), %d0
  move.l %d0, call_seen_bits+12
  moveq #0, %d0
  rts
  .cfi_endproc
.size observe_call_varargs, .-observe_call_varargs

.globl capture_call_return64
.type capture_call_return64,@function
capture_call_return64:
  FRAME
  suba.l #16, %sp
  .cfi_adjust_cfa_offset 16
  move.l 20(%sp), 0(%sp)
  move.l 24(%sp), 4(%sp)
  move.l 28(%sp), 8(%sp)
  move.l 32(%sp), 12(%sp)
  jsr result_call_return64
  fmove.l %fpsr, %d0
  movea.l 36(%sp), %a0
  fmove.d %fp0, (%a0)
  movea.l 40(%sp), %a0
  move.l %d0, (%a0)
  fmove.l %d0, %fpsr
  adda.l #16, %sp
  .cfi_adjust_cfa_offset -16
  rts
  .cfi_endproc
.size capture_call_return64, .-capture_call_return64
.section .note.GNU-stack,"",@progbits
