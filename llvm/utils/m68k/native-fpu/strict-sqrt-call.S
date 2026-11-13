.text
.globl call_strict_f32_sqrt_dynamic
.type call_strict_f32_sqrt_dynamic,@function
call_strict_f32_sqrt_dynamic:
  move.l 4(%sp), -(%sp)
  jsr strict_f32_sqrt_dynamic
  adda.l #4, %sp
  fmove.l %fpsr, %d0
  move.l 12(%sp), %a0
  move.l %d0, (%a0)
  move.l 8(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_sqrt_dynamic, .-call_strict_f32_sqrt_dynamic
.globl call_strict_f32_sqrt_nearest
.type call_strict_f32_sqrt_nearest,@function
call_strict_f32_sqrt_nearest:
  move.l 4(%sp), -(%sp)
  jsr strict_f32_sqrt_nearest
  adda.l #4, %sp
  fmove.l %fpsr, %d0
  move.l 12(%sp), %a0
  move.l %d0, (%a0)
  move.l 8(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_sqrt_nearest, .-call_strict_f32_sqrt_nearest
.globl call_strict_f32_sqrt_zero
.type call_strict_f32_sqrt_zero,@function
call_strict_f32_sqrt_zero:
  move.l 4(%sp), -(%sp)
  jsr strict_f32_sqrt_zero
  adda.l #4, %sp
  fmove.l %fpsr, %d0
  move.l 12(%sp), %a0
  move.l %d0, (%a0)
  move.l 8(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_sqrt_zero, .-call_strict_f32_sqrt_zero
.globl call_strict_f32_sqrt_down
.type call_strict_f32_sqrt_down,@function
call_strict_f32_sqrt_down:
  move.l 4(%sp), -(%sp)
  jsr strict_f32_sqrt_down
  adda.l #4, %sp
  fmove.l %fpsr, %d0
  move.l 12(%sp), %a0
  move.l %d0, (%a0)
  move.l 8(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_sqrt_down, .-call_strict_f32_sqrt_down
.globl call_strict_f32_sqrt_up
.type call_strict_f32_sqrt_up,@function
call_strict_f32_sqrt_up:
  move.l 4(%sp), -(%sp)
  jsr strict_f32_sqrt_up
  adda.l #4, %sp
  fmove.l %fpsr, %d0
  move.l 12(%sp), %a0
  move.l %d0, (%a0)
  move.l 8(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_sqrt_up, .-call_strict_f32_sqrt_up
.globl call_strict_f32_sqrt_away
.type call_strict_f32_sqrt_away,@function
call_strict_f32_sqrt_away:
  move.l 4(%sp), -(%sp)
  jsr strict_f32_sqrt_away
  adda.l #4, %sp
  fmove.l %fpsr, %d0
  move.l 12(%sp), %a0
  move.l %d0, (%a0)
  move.l 8(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_sqrt_away, .-call_strict_f32_sqrt_away
.globl call_strict_f64_sqrt_dynamic
.type call_strict_f64_sqrt_dynamic,@function
call_strict_f64_sqrt_dynamic:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f64_sqrt_dynamic
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_sqrt_dynamic, .-call_strict_f64_sqrt_dynamic
.globl call_strict_f64_sqrt_nearest
.type call_strict_f64_sqrt_nearest,@function
call_strict_f64_sqrt_nearest:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f64_sqrt_nearest
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_sqrt_nearest, .-call_strict_f64_sqrt_nearest
.globl call_strict_f64_sqrt_zero
.type call_strict_f64_sqrt_zero,@function
call_strict_f64_sqrt_zero:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f64_sqrt_zero
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_sqrt_zero, .-call_strict_f64_sqrt_zero
.globl call_strict_f64_sqrt_down
.type call_strict_f64_sqrt_down,@function
call_strict_f64_sqrt_down:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f64_sqrt_down
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_sqrt_down, .-call_strict_f64_sqrt_down
.globl call_strict_f64_sqrt_up
.type call_strict_f64_sqrt_up,@function
call_strict_f64_sqrt_up:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f64_sqrt_up
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_sqrt_up, .-call_strict_f64_sqrt_up
.globl call_strict_f64_sqrt_away
.type call_strict_f64_sqrt_away,@function
call_strict_f64_sqrt_away:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f64_sqrt_away
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_sqrt_away, .-call_strict_f64_sqrt_away
.section .note.GNU-stack,"",@progbits
