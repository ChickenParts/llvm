| SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
.text
.globl _asm_produce
_asm_produce:
  move.l (4,%sp),%d0
  move.l %d0,(%a1)
  move.l (8,%sp),%d0
  move.l %d0,(4,%a1)
  move.l #123,(8,%a1)
  move.l %a1,%d0
  rts
.globl _asm_call
_asm_call:
  suba.l #12,%sp
  move.l %sp,%a1
  move.l #22,-(%sp)
  move.l #11,-(%sp)
  jsr _c_produce
  adda.l #8,%sp
  move.l (%sp),%d0
  cmpi.l #11,%d0
  bne .Lbad
  move.l (4,%sp),%d0
  cmpi.l #22,%d0
  bne .Lbad
  move.l (8,%sp),%d0
  cmpi.l #123,%d0
  bne .Lbad
  moveq #0,%d0
  adda.l #12,%sp
  rts
.Lbad:
  moveq #1,%d0
  adda.l #12,%sp
  rts
.globl _asm_six
_asm_six:
  move.w #1,(%a1)
  move.w #2,(2,%a1)
  move.w #3,(4,%a1)
  move.l %a1,%d0
  rts
