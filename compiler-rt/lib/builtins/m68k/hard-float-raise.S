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
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #4, %sp
  .cfi_adjust_cfa_offset 4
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
  .cfi_adjust_cfa_offset -4
  rts
  .cfi_endproc
.size __m68k_strict_raise_snan, .-__m68k_strict_raise_snan

.globl __m68k_strict_raise_invalid
.type __m68k_strict_raise_invalid,@function
__m68k_strict_raise_invalid:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #12, %sp
  .cfi_adjust_cfa_offset 12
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
  .cfi_adjust_cfa_offset -12
  rts
  .cfi_endproc
.size __m68k_strict_raise_invalid, .-__m68k_strict_raise_invalid

.globl __m68k_strict_raise_inexact
.type __m68k_strict_raise_inexact,@function
__m68k_strict_raise_inexact:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #8, %sp
  .cfi_adjust_cfa_offset 8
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
  .cfi_adjust_cfa_offset -8
  rts
  .cfi_endproc
.size __m68k_strict_raise_inexact, .-__m68k_strict_raise_inexact

/* The operand is an exact binary64 power of two.  The single-precision
 * store produces the requested overflow or underflow with caller FPCR. */
.macro STRICT_RAISE_STORE name, high, current
.globl \name
.type \name,@function
\name:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #16, %sp
  .cfi_adjust_cfa_offset 16
  fmove.l %fpsr, %d0
  move.l %d0, 12(%sp)
  move.l #\high, 0(%sp)
  clr.l 4(%sp)
  fmove.d 0(%sp), %fp0
  fmove.l 12(%sp), %fpsr
  fmove.s %fp0, 8(%sp)
  fmove.l %fpsr, %d0
  andi.l #0x000000ff, %d0
  ori.l #\current, %d0
  move.l 12(%sp), %d1
  andi.l #0xffff0000, %d1
  or.l %d1, %d0
  fmove.l %d0, %fpsr
  adda.l #16, %sp
  .cfi_adjust_cfa_offset -16
  rts
  .cfi_endproc
.size \name, .-\name
.endm

STRICT_RAISE_STORE __m68k_strict_raise_tiny_exact, 0x36a00000, 0x0800
STRICT_RAISE_STORE __m68k_strict_raise_tiny_inexact, 0x36900000, 0x0a00
STRICT_RAISE_STORE __m68k_strict_raise_overflow, 0x47f00000, 0x1200

.globl __m68k_strict_raise_divzero
.type __m68k_strict_raise_divzero,@function
__m68k_strict_raise_divzero:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #12, %sp
  .cfi_adjust_cfa_offset 12
  fmove.l %fpsr, %d0
  move.l %d0, 8(%sp)
  move.l #0x3f800000, 0(%sp)
  clr.l 4(%sp)
  fmove.s 0(%sp), %fp0
  fmove.s 4(%sp), %fp1
  fmove.l 8(%sp), %fpsr
  fdiv.x %fp1, %fp0
  fmove.l %fpsr, %d0
  andi.l #0x000000ff, %d0
  ori.l #0x0400, %d0
  move.l 8(%sp), %d1
  andi.l #0xffff0000, %d1
  or.l %d1, %d0
  fmove.l %d0, %fpsr
  adda.l #12, %sp
  .cfi_adjust_cfa_offset -12
  rts
  .cfi_endproc
.size __m68k_strict_raise_divzero, .-__m68k_strict_raise_divzero

.globl __m68k_strict_clear_current
.type __m68k_strict_clear_current,@function
__m68k_strict_clear_current:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  fmove.l %fpsr, %d0
  andi.l #0xffff00ff, %d0
  fmove.l %d0, %fpsr
  rts
  .cfi_endproc
.size __m68k_strict_clear_current, .-__m68k_strict_clear_current
.section .note.GNU-stack,"",@progbits
