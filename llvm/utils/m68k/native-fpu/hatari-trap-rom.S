# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Standalone supervisor ROM: masked controls, then enabled direct and strict traps.
# Stage in RAM survives register use inside the linked compiler runtime.
.text
.globl _start
_start:
  .short 0x602e
  .short 0x0300
  .long start
  .long 0xe00000
  .space 36
start:
  move.w #0x2700,%sr
  lea 0x20000,%sp
  move.l #operr_handler,0xd0
  move.l #inex_handler,0xc4
  move.l #0,0x3004
  moveq #0,%d0
  fmove.l %d0,%fpcr
  fmove.l %d0,%fpsr
  fmove.s negone,%fp0
  fsqrt.x %fp0,%fp0
  fmove.l %fpsr,%d1
  and.l #0x80,%d1
  beq fail1
  moveq #0,%d0
  fmove.l %d0,%fpsr
  fmove.s one,%fp0
  fmove.s three,%fp1
  fdiv.x %fp1,%fp0
  fmove.l %fpsr,%d1
  and.l #8,%d1
  beq fail2
  moveq #0,%d0
  fmove.l %d0,%fpsr
  move.l #1,0x3004
  move.l #0x2000,%d0
  fmove.l %d0,%fpcr
  fmove.l %fpcr,%d1
  cmp.l %d0,%d1
  bne fail5
  fmove.s negone,%fp0
  fsqrt.x %fp0,%fp0
  fnop
  moveq #3,%d7
  bra exit
operr_handler:
  cmp.l #3,0x3004
  beq strict_div
  cmp.l #1,0x3004
  bne fail6
  move.l #2,0x3004
  lea 0x20000,%sp
  moveq #0,%d0
  fmove.l %d0,%fpcr
  fmove.l %d0,%fpsr
  move.l #0x200,%d0
  fmove.l %d0,%fpcr
  fmove.l %fpcr,%d1
  cmp.l %d0,%d1
  bne fail5
  fmove.s one,%fp0
  fmove.s three,%fp1
  fdiv.x %fp1,%fp0
  fnop
  moveq #4,%d7
  bra exit
inex_handler:
  cmp.l #4,0x3004
  beq success
  cmp.l #2,0x3004
  bne fail6
  lea 0x20000,%sp
  moveq #0,%d0
  fmove.l %d0,%fpcr
  fmove.l %d0,%fpsr
  move.l #3,0x3004
  move.l #0x2000,%d0
  fmove.l %d0,%fpcr
  pea 0x3000
  move.l #0xbf800000,-(%sp)
  jsr strict_sqrt_probe
  moveq #7,%d7
  bra exit
strict_div:
  lea 0x20000,%sp
  moveq #0,%d0
  fmove.l %d0,%fpcr
  fmove.l %d0,%fpsr
  move.l #4,0x3004
  move.l #0x200,%d0
  fmove.l %d0,%fpcr
  pea 0x3000
  move.l #0x40400000,-(%sp)
  move.l #0x3f800000,-(%sp)
  jsr strict_div_probe
  moveq #8,%d7
  bra exit
success:
  moveq #0,%d7
  bra exit
fail5:
  moveq #5,%d7
  bra exit
fail6:
  moveq #6,%d7
  bra exit
fail1:
  moveq #1,%d7
  bra exit
fail2:
  moveq #2,%d7
exit:
  lea 0x20000,%sp
  moveq #0,%d0
  fmove.l %d0,%fpcr
  pea name
  subq.l #4,%sp
  .short 0x7300
  addq.l #8,%sp
  move.l %d7,-(%sp)
  move.l %d0,-(%sp)
  subq.l #4,%sp
  .short 0x7301
hang:
  bra hang
name: .asciz "NF_EXIT"
.align 2
negone: .long 0xbf800000
one: .long 0x3f800000
three: .long 0x40400000
