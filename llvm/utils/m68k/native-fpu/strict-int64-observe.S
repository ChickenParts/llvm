.text
.macro FRAME
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
.endm

.globl strict_i64_take_f32
.type strict_i64_take_f32,@function
strict_i64_take_f32:
  FRAME
  fmove.l %fpsr, %d0
  move.l %d0, strict_i64_argument_status
  clr.l strict_i64_argument_bits
  move.l 4(%sp), %d0
  move.l %d0, strict_i64_argument_bits+4
  addq.l #1, strict_i64_argument_calls
  rts
  .cfi_endproc
.size strict_i64_take_f32, .-strict_i64_take_f32

.globl strict_i64_take_f64
.type strict_i64_take_f64,@function
strict_i64_take_f64:
  FRAME
  fmove.l %fpsr, %d0
  move.l %d0, strict_i64_argument_status
  move.l 4(%sp), %d0
  move.l %d0, strict_i64_argument_bits
  move.l 8(%sp), %d0
  move.l %d0, strict_i64_argument_bits+4
  addq.l #1, strict_i64_argument_calls
  rts
  .cfi_endproc
.size strict_i64_take_f64, .-strict_i64_take_f64

.macro OBSERVE_RETURN name, callee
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

OBSERVE_RETURN observe_return_signed_f32, raw_return_signed_f32
OBSERVE_RETURN observe_return_unsigned_f32, raw_return_unsigned_f32
OBSERVE_RETURN observe_return_signed_f64, raw_return_signed_f64
OBSERVE_RETURN observe_return_unsigned_f64, raw_return_unsigned_f64

.section .note.GNU-stack,"",@progbits
