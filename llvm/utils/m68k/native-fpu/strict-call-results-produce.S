.text
.macro PRODUCER name
.globl \name
.type \name,@function
\name:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  addq.l #1, call_result_count
  movea.l 4(%sp), %a0
  fmovem.x (%a0), %fp0
  move.l 8(%sp), %d0
  fmove.l %d0, %fpsr
  rts
  .cfi_endproc
.size \name, .-\name
.endm
PRODUCER call_produce_sf
PRODUCER call_produce_df

.globl call_clobber_fp0
.type call_clobber_fp0,@function
call_clobber_fp0:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  addq.l #1, call_clobber_count
  lea (.Ltwo,%pc), %a0
  fmovem.x (%a0), %fp0
  move.l 4(%sp), %d0
  fmove.l %d0, %fpcr
  move.l 8(%sp), %d0
  fmove.l %d0, %fpsr
  rts
  .cfi_endproc
.size call_clobber_fp0, .-call_clobber_fp0
.p2align 2
.Ltwo:
  .long 0x40000000, 0x80000000, 0
.section .note.GNU-stack,"",@progbits
