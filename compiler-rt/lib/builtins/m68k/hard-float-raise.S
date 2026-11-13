/*===-- hard-float-raise.S - M68k strict exception raisers ----------------===*
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 * Leave FPCR untouched. Preserve the caller's condition codes and quotient,
 * accrued exception state, and the operation's architectural current
 * exception. The FP instruction raises the exception; writing the FPSR
 * afterward restores the other fields without causing another FP exception.
 * A trap handler can observe the synthetic operands and intermediate status.
 *===----------------------------------------------------------------------===*/
.text
.globl __m68k_strict_raise_snan
.type __m68k_strict_raise_snan,@function
__m68k_strict_raise_snan:
  suba.l #4, %sp
  fmove.l %fpsr, %d0
  andi.l #0xffff0000, %d0
  move.l %d0, 0(%sp)
  fmove.d 8(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x000000ff, %d0
  ori.l #0x4000, %d0
  or.l 0(%sp), %d0
  fmove.l %d0, %fpsr
  adda.l #4, %sp
  rts
.size __m68k_strict_raise_snan, .-__m68k_strict_raise_snan

.globl __m68k_strict_raise_invalid
.type __m68k_strict_raise_invalid,@function
__m68k_strict_raise_invalid:
  suba.l #12, %sp
  fmove.l %fpsr, %d0
  andi.l #0xffff0000, %d0
  move.l %d0, 8(%sp)
  move.l #0x7ff80000, 0(%sp)
  clr.l 4(%sp)
  fmove.d 0(%sp), %fp0
  fmove.l %fp0, %d0
  fmove.l %fpsr, %d0
  andi.l #0x000000ff, %d0
  ori.l #0x2000, %d0
  or.l 8(%sp), %d0
  fmove.l %d0, %fpsr
  adda.l #12, %sp
  rts
.size __m68k_strict_raise_invalid, .-__m68k_strict_raise_invalid

.globl __m68k_strict_raise_inexact
.type __m68k_strict_raise_inexact,@function
__m68k_strict_raise_inexact:
  suba.l #8, %sp
  fmove.l %fpsr, %d0
  andi.l #0xffff0000, %d0
  move.l %d0, 4(%sp)
  move.l #0x3f000000, 0(%sp)
  fmove.s 0(%sp), %fp0
  fmove.l %fp0, %d0
  fmove.l %fpsr, %d0
  andi.l #0x000000ff, %d0
  ori.l #0x0200, %d0
  or.l 4(%sp), %d0
  fmove.l %d0, %fpsr
  adda.l #8, %sp
  rts
.size __m68k_strict_raise_inexact, .-__m68k_strict_raise_inexact

.globl __m68k_strict_clear_current
.type __m68k_strict_clear_current,@function
__m68k_strict_clear_current:
  fmove.l %fpsr, %d0
  andi.l #0xffff00ff, %d0
  fmove.l %d0, %fpsr
  rts
.size __m68k_strict_clear_current, .-__m68k_strict_clear_current
.section .note.GNU-stack,"",@progbits
