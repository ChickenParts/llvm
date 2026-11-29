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
  move.l #vec48,0xc0
  move.l #vec50,0xc8
  move.l #vec51,0xcc
  move.l #vec53,0xd4
  move.l #vec54,0xd8
  move.l #vec55,0xdc
  move.l #0,0x300c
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
  beq family0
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
# The vector and continuation live in RAM: a compiler-rt operation may use
# every caller-saved register before it raises the enabled exception.
.macro family_setup vector, enables, next
  lea 0x20000,%sp
  moveq #0,%d0
  fmove.l %d0,%fpcr
  fmove.l %d0,%fpsr
  move.l #5,0x3004
  move.l #\vector,0x300c
  move.l #\next,0x3010
  move.l #\enables,%d0
  fmove.l %d0,%fpcr
  fmove.l %fpcr,%d1
  cmp.l %d0,%d1
  bne fail5
.endm

# The second enable is INEX (or OPERR for SNAN). Each unexpected vector
# or normal continuation fails.
family0:
  family_setup 50,0x600,family1
  fmove.s one,%fp0
  fmove.s zero,%fp1
  fdiv.x %fp1,%fp0
  fnop
  moveq #10,%d7
  bra exit
family1:
  family_setup 53,0x1200,family2
  fmove.d huge,%fp0
  fmove.s %fp0,0x3000
  fnop
  moveq #11,%d7
  bra exit
family2:
  family_setup 51,0xa00,family3
  fmove.d tiny,%fp0
  fmove.s %fp0,0x3000
  fnop
  moveq #12,%d7
  bra exit
family3:
  family_setup 54,0x6000,family4
  fmove.s snan,%fp0
  fnop
  moveq #13,%d7
  bra exit
family4:
  family_setup 50,0x600,family5
  pea 0x3000
  move.l #0,-(%sp)
  move.l #0x3f800000,-(%sp)
  jsr strict_div_probe
  fnop
  moveq #14,%d7
  bra exit
family5:
  family_setup 53,0x1200,family6
  pea 0x3000
  move.l #0x40000000,-(%sp)
  move.l #0x7f7fffff,-(%sp)
  jsr strict_mul_probe
  fnop
  moveq #15,%d7
  bra exit
family6:
  family_setup 51,0xa00,family7
  pea 0x3000
  move.l #0x33000000,-(%sp)
  move.l #0x00800000,-(%sp)
  jsr strict_mul_probe
  fnop
  moveq #16,%d7
  bra exit
family7:
  family_setup 54,0x6000,success
  pea 0x3000
  move.l #0x3f800000,-(%sp)
  move.l #0x7f800001,-(%sp)
  jsr strict_snan
  fnop
  moveq #17,%d7
  bra exit
vec48:
  moveq #48,%d7
  bra family_trap
vec50:
  moveq #50,%d7
  bra family_trap
vec51:
  moveq #51,%d7
  bra family_trap
vec53:
  moveq #53,%d7
  bra family_trap
vec54:
  moveq #54,%d7
  bra family_trap
vec55:
  moveq #55,%d7
family_trap:
  cmp.l 0x300c,%d7
  bne fail6
  move.l 0x3010,%a0
  jmp (%a0)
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

zero: .long 0
huge: .long 0x47f00000,0
tiny: .long 0x36900000,0
snan: .long 0x7f800001
