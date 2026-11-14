/* Observe FPSR before moving the returned FP0 value to integer storage.
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 */
.text
.globl observe_static_signed_nearest
.type observe_static_signed_nearest,@function
observe_static_signed_nearest:
  suba.l #8, %sp
  move.l 12(%sp), %d0
  move.l %d0, 0(%sp)
  jsr strict_static_signed_nearest
  fmove.l %fpsr, %d1
  move.l 16(%sp), %a0
  move.l %d1, (%a0)
  fmove.s %fp0, 4(%sp)
  move.l 4(%sp), %d0
  adda.l #8, %sp
  rts
.size observe_static_signed_nearest, .-observe_static_signed_nearest
.section .note.GNU-stack,"",@progbits
