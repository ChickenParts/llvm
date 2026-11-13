.text
.globl call_strict_f32_fadd_dynamic
.type call_strict_f32_fadd_dynamic,@function
call_strict_f32_fadd_dynamic:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fadd_dynamic
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fadd_dynamic, .-call_strict_f32_fadd_dynamic
.globl call_strict_f32_fadd_nearest
.type call_strict_f32_fadd_nearest,@function
call_strict_f32_fadd_nearest:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fadd_nearest
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fadd_nearest, .-call_strict_f32_fadd_nearest
.globl call_strict_f32_fadd_zero
.type call_strict_f32_fadd_zero,@function
call_strict_f32_fadd_zero:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fadd_zero
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fadd_zero, .-call_strict_f32_fadd_zero
.globl call_strict_f32_fadd_down
.type call_strict_f32_fadd_down,@function
call_strict_f32_fadd_down:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fadd_down
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fadd_down, .-call_strict_f32_fadd_down
.globl call_strict_f32_fadd_up
.type call_strict_f32_fadd_up,@function
call_strict_f32_fadd_up:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fadd_up
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fadd_up, .-call_strict_f32_fadd_up
.globl call_strict_f32_fadd_away
.type call_strict_f32_fadd_away,@function
call_strict_f32_fadd_away:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fadd_away
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fadd_away, .-call_strict_f32_fadd_away
.globl call_strict_f32_fsub_dynamic
.type call_strict_f32_fsub_dynamic,@function
call_strict_f32_fsub_dynamic:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fsub_dynamic
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fsub_dynamic, .-call_strict_f32_fsub_dynamic
.globl call_strict_f32_fsub_nearest
.type call_strict_f32_fsub_nearest,@function
call_strict_f32_fsub_nearest:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fsub_nearest
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fsub_nearest, .-call_strict_f32_fsub_nearest
.globl call_strict_f32_fsub_zero
.type call_strict_f32_fsub_zero,@function
call_strict_f32_fsub_zero:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fsub_zero
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fsub_zero, .-call_strict_f32_fsub_zero
.globl call_strict_f32_fsub_down
.type call_strict_f32_fsub_down,@function
call_strict_f32_fsub_down:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fsub_down
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fsub_down, .-call_strict_f32_fsub_down
.globl call_strict_f32_fsub_up
.type call_strict_f32_fsub_up,@function
call_strict_f32_fsub_up:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fsub_up
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fsub_up, .-call_strict_f32_fsub_up
.globl call_strict_f32_fsub_away
.type call_strict_f32_fsub_away,@function
call_strict_f32_fsub_away:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fsub_away
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fsub_away, .-call_strict_f32_fsub_away
.globl call_strict_f64_fadd_dynamic
.type call_strict_f64_fadd_dynamic,@function
call_strict_f64_fadd_dynamic:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fadd_dynamic
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fadd_dynamic, .-call_strict_f64_fadd_dynamic
.globl call_strict_f64_fadd_nearest
.type call_strict_f64_fadd_nearest,@function
call_strict_f64_fadd_nearest:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fadd_nearest
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fadd_nearest, .-call_strict_f64_fadd_nearest
.globl call_strict_f64_fadd_zero
.type call_strict_f64_fadd_zero,@function
call_strict_f64_fadd_zero:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fadd_zero
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fadd_zero, .-call_strict_f64_fadd_zero
.globl call_strict_f64_fadd_down
.type call_strict_f64_fadd_down,@function
call_strict_f64_fadd_down:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fadd_down
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fadd_down, .-call_strict_f64_fadd_down
.globl call_strict_f64_fadd_up
.type call_strict_f64_fadd_up,@function
call_strict_f64_fadd_up:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fadd_up
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fadd_up, .-call_strict_f64_fadd_up
.globl call_strict_f64_fadd_away
.type call_strict_f64_fadd_away,@function
call_strict_f64_fadd_away:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fadd_away
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fadd_away, .-call_strict_f64_fadd_away
.globl call_strict_f64_fsub_dynamic
.type call_strict_f64_fsub_dynamic,@function
call_strict_f64_fsub_dynamic:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fsub_dynamic
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fsub_dynamic, .-call_strict_f64_fsub_dynamic
.globl call_strict_f64_fsub_nearest
.type call_strict_f64_fsub_nearest,@function
call_strict_f64_fsub_nearest:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fsub_nearest
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fsub_nearest, .-call_strict_f64_fsub_nearest
.globl call_strict_f64_fsub_zero
.type call_strict_f64_fsub_zero,@function
call_strict_f64_fsub_zero:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fsub_zero
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fsub_zero, .-call_strict_f64_fsub_zero
.globl call_strict_f64_fsub_down
.type call_strict_f64_fsub_down,@function
call_strict_f64_fsub_down:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fsub_down
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fsub_down, .-call_strict_f64_fsub_down
.globl call_strict_f64_fsub_up
.type call_strict_f64_fsub_up,@function
call_strict_f64_fsub_up:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fsub_up
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fsub_up, .-call_strict_f64_fsub_up
.globl call_strict_f64_fsub_away
.type call_strict_f64_fsub_away,@function
call_strict_f64_fsub_away:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fsub_away
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fsub_away, .-call_strict_f64_fsub_away
.section .note.GNU-stack,"",@progbits
