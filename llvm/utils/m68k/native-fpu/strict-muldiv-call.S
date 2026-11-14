.text
.globl call_strict_f32_fmul_dynamic
.type call_strict_f32_fmul_dynamic,@function
call_strict_f32_fmul_dynamic:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fmul_dynamic
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fmul_dynamic, .-call_strict_f32_fmul_dynamic
.globl call_strict_f32_fmul_nearest
.type call_strict_f32_fmul_nearest,@function
call_strict_f32_fmul_nearest:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fmul_nearest
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fmul_nearest, .-call_strict_f32_fmul_nearest
.globl call_strict_f32_fmul_zero
.type call_strict_f32_fmul_zero,@function
call_strict_f32_fmul_zero:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fmul_zero
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fmul_zero, .-call_strict_f32_fmul_zero
.globl call_strict_f32_fmul_down
.type call_strict_f32_fmul_down,@function
call_strict_f32_fmul_down:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fmul_down
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fmul_down, .-call_strict_f32_fmul_down
.globl call_strict_f32_fmul_up
.type call_strict_f32_fmul_up,@function
call_strict_f32_fmul_up:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fmul_up
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fmul_up, .-call_strict_f32_fmul_up
.globl call_strict_f32_fmul_away
.type call_strict_f32_fmul_away,@function
call_strict_f32_fmul_away:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fmul_away
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fmul_away, .-call_strict_f32_fmul_away
.globl call_strict_f32_fdiv_dynamic
.type call_strict_f32_fdiv_dynamic,@function
call_strict_f32_fdiv_dynamic:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fdiv_dynamic
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fdiv_dynamic, .-call_strict_f32_fdiv_dynamic
.globl call_strict_f32_fdiv_nearest
.type call_strict_f32_fdiv_nearest,@function
call_strict_f32_fdiv_nearest:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fdiv_nearest
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fdiv_nearest, .-call_strict_f32_fdiv_nearest
.globl call_strict_f32_fdiv_zero
.type call_strict_f32_fdiv_zero,@function
call_strict_f32_fdiv_zero:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fdiv_zero
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fdiv_zero, .-call_strict_f32_fdiv_zero
.globl call_strict_f32_fdiv_down
.type call_strict_f32_fdiv_down,@function
call_strict_f32_fdiv_down:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fdiv_down
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fdiv_down, .-call_strict_f32_fdiv_down
.globl call_strict_f32_fdiv_up
.type call_strict_f32_fdiv_up,@function
call_strict_f32_fdiv_up:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fdiv_up
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fdiv_up, .-call_strict_f32_fdiv_up
.globl call_strict_f32_fdiv_away
.type call_strict_f32_fdiv_away,@function
call_strict_f32_fdiv_away:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_f32_fdiv_away
  adda.l #8, %sp
  fmove.l %fpsr, %d0
  move.l 16(%sp), %a0
  move.l %d0, (%a0)
  move.l 12(%sp), %a0
  fmove.s %fp0, (%a0)
  rts
.size call_strict_f32_fdiv_away, .-call_strict_f32_fdiv_away
.globl call_strict_f64_fmul_dynamic
.type call_strict_f64_fmul_dynamic,@function
call_strict_f64_fmul_dynamic:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fmul_dynamic
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fmul_dynamic, .-call_strict_f64_fmul_dynamic
.globl call_strict_f64_fmul_nearest
.type call_strict_f64_fmul_nearest,@function
call_strict_f64_fmul_nearest:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fmul_nearest
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fmul_nearest, .-call_strict_f64_fmul_nearest
.globl call_strict_f64_fmul_zero
.type call_strict_f64_fmul_zero,@function
call_strict_f64_fmul_zero:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fmul_zero
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fmul_zero, .-call_strict_f64_fmul_zero
.globl call_strict_f64_fmul_down
.type call_strict_f64_fmul_down,@function
call_strict_f64_fmul_down:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fmul_down
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fmul_down, .-call_strict_f64_fmul_down
.globl call_strict_f64_fmul_up
.type call_strict_f64_fmul_up,@function
call_strict_f64_fmul_up:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fmul_up
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fmul_up, .-call_strict_f64_fmul_up
.globl call_strict_f64_fmul_away
.type call_strict_f64_fmul_away,@function
call_strict_f64_fmul_away:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fmul_away
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fmul_away, .-call_strict_f64_fmul_away
.globl call_strict_f64_fdiv_dynamic
.type call_strict_f64_fdiv_dynamic,@function
call_strict_f64_fdiv_dynamic:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fdiv_dynamic
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fdiv_dynamic, .-call_strict_f64_fdiv_dynamic
.globl call_strict_f64_fdiv_nearest
.type call_strict_f64_fdiv_nearest,@function
call_strict_f64_fdiv_nearest:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fdiv_nearest
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fdiv_nearest, .-call_strict_f64_fdiv_nearest
.globl call_strict_f64_fdiv_zero
.type call_strict_f64_fdiv_zero,@function
call_strict_f64_fdiv_zero:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fdiv_zero
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fdiv_zero, .-call_strict_f64_fdiv_zero
.globl call_strict_f64_fdiv_down
.type call_strict_f64_fdiv_down,@function
call_strict_f64_fdiv_down:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fdiv_down
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fdiv_down, .-call_strict_f64_fdiv_down
.globl call_strict_f64_fdiv_up
.type call_strict_f64_fdiv_up,@function
call_strict_f64_fdiv_up:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fdiv_up
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fdiv_up, .-call_strict_f64_fdiv_up
.globl call_strict_f64_fdiv_away
.type call_strict_f64_fdiv_away,@function
call_strict_f64_fdiv_away:
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  move.l 16(%sp), -(%sp)
  jsr strict_f64_fdiv_away
  adda.l #16, %sp
  fmove.l %fpsr, %d0
  move.l 24(%sp), %a0
  move.l %d0, (%a0)
  move.l 20(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size call_strict_f64_fdiv_away, .-call_strict_f64_fdiv_away
.section .note.GNU-stack,"",@progbits
