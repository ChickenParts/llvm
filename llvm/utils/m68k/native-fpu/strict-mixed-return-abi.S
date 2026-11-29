/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Capture FP0 before a typed move can alter a signaling NaN. */
.text
.macro WRAP32 name, target
.globl \name
\name:
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  jsr (\target@PLT,%pc)
  adda.l #12, %sp
  move.l 16(%sp), %a0
  fmovem.x %fp0, (%a0)
  rts
.endm
.macro WRAP64 name, target
.globl \name
\name:
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  jsr (\target@PLT,%pc)
  adda.l #20, %sp
  move.l 24(%sp), %a0
  fmovem.x %fp0, (%a0)
  rts
.endm
WRAP32 capture_ir32, mixed_select32
WRAP64 capture_ir64, mixed_phi64
WRAP32 capture_c32, mixed_c32
WRAP64 capture_c64, mixed_c64
.section .note.GNU-stack,"",@progbits
