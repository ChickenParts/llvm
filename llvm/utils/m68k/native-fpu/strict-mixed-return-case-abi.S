/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
.text
.globl capture_mixed
capture_mixed:
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  jsr (mixed_case@PLT,%pc)
  adda.l #12, %sp
  move.l 16(%sp), %a0
  fmovem.x %fp0, (%a0)
  rts
.section .note.GNU-stack,"",@progbits
