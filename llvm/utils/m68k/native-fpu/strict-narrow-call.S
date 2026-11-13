.text
.macro NARROW_WRAPPER name, target
.globl \name
.type \name,@function
\name:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr \target
  addq.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size \name, .-\name
.endm
NARROW_WRAPPER call_narrow_dynamic, narrow_dynamic
NARROW_WRAPPER call_narrow_nearest, narrow_nearest
NARROW_WRAPPER call_narrow_zero, narrow_zero
NARROW_WRAPPER call_narrow_down, narrow_down
NARROW_WRAPPER call_narrow_up, narrow_up
NARROW_WRAPPER call_narrow_away, narrow_away
.section .note.GNU-stack,"",@progbits
.text
.globl call_narrow_loaded_observe
.type call_narrow_loaded_observe,@function
call_narrow_loaded_observe:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr narrow_loaded_observe
  addq.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_narrow_loaded_observe, .-call_narrow_loaded_observe
.globl call_narrow_unused_snan
.type call_narrow_unused_snan,@function
call_narrow_unused_snan:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr narrow_unused_snan
  addq.l #8, %sp
  rts
.size call_narrow_unused_snan, .-call_narrow_unused_snan
