/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
.text
.macro WRAP32 name, target
.globl \name
\name:
  move.l 4(%sp), -(%sp)
  jsr (\target@PLT,%pc)
  adda.l #4, %sp
  move.l 8(%sp), %a0
  fmovem.x %fp0, (%a0)
  rts
.endm
.macro WRAP64 name, target
.globl \name
\name:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr (\target@PLT,%pc)
  adda.l #8, %sp
  move.l 12(%sp), %a0
  fmovem.x %fp0, (%a0)
  rts
.endm
WRAP32 capture_ir32, phi32
WRAP64 capture_ir64, phi64
WRAP32 capture_c32, c_phi32
WRAP64 capture_c64, c_phi64
.section .note.GNU-stack,"",@progbits
