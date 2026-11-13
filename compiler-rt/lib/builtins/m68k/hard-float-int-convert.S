/*===-- hard-float-int-convert.S - M68k strict integer conversions ---------===*
 *
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 * Construct an exact double in [2^52, 2^52 + 2^32), then subtract 2^52
 * (or 2^52 + 2^31 for signed input). The subtraction is exact. The typed
 * store performs the only rounding and preserves its status across reload.
 * Zero bypasses the subtraction so downward rounding cannot produce -0.
 *===----------------------------------------------------------------------===*/
.text
.globl __m68k_strict_floatsisf
.type __m68k_strict_floatsisf,@function
__m68k_strict_floatsisf:
  suba.l #24, %sp
  move.l 28(%sp), %d0
  beq .Lzero_signed_s
  eori.l #0x80000000, %d0
  move.l #0x43300000, 0(%sp)
  move.l %d0, 4(%sp)
  move.l #0x43300000, 8(%sp)
  move.l #0x80000000, 12(%sp)
  fmove.d 0(%sp), %fp0
  fmove.d 8(%sp), %fp1
  fdsub.x %fp1, %fp0
  fmove.s %fp0, 16(%sp)
  fmove.l %fpsr, %d0
  fmove.s 16(%sp), %fp0
  fmove.l %d0, %fpsr
  adda.l #24, %sp
  rts
.Lzero_signed_s:
  moveq #0, %d0
  move.l %d0, 16(%sp)
  fmove.s 16(%sp), %fp0
  adda.l #24, %sp
  rts
.size __m68k_strict_floatsisf, .-__m68k_strict_floatsisf
.globl __m68k_strict_floatsidf
.type __m68k_strict_floatsidf,@function
__m68k_strict_floatsidf:
  suba.l #24, %sp
  move.l 28(%sp), %d0
  beq .Lzero_signed_d
  eori.l #0x80000000, %d0
  move.l #0x43300000, 0(%sp)
  move.l %d0, 4(%sp)
  move.l #0x43300000, 8(%sp)
  move.l #0x80000000, 12(%sp)
  fmove.d 0(%sp), %fp0
  fmove.d 8(%sp), %fp1
  fdsub.x %fp1, %fp0
  fmove.d %fp0, 16(%sp)
  fmove.l %fpsr, %d0
  fmove.d 16(%sp), %fp0
  fmove.l %d0, %fpsr
  adda.l #24, %sp
  rts
.Lzero_signed_d:
  moveq #0, %d0
  move.l %d0, 16(%sp)
  fmove.s 16(%sp), %fp0
  adda.l #24, %sp
  rts
.size __m68k_strict_floatsidf, .-__m68k_strict_floatsidf
.globl __m68k_strict_floatunsisf
.type __m68k_strict_floatunsisf,@function
__m68k_strict_floatunsisf:
  suba.l #24, %sp
  move.l 28(%sp), %d0
  beq .Lzero_unsigned_s
  move.l #0x43300000, 0(%sp)
  move.l %d0, 4(%sp)
  move.l #0x43300000, 8(%sp)
  move.l #0, 12(%sp)
  fmove.d 0(%sp), %fp0
  fmove.d 8(%sp), %fp1
  fdsub.x %fp1, %fp0
  fmove.s %fp0, 16(%sp)
  fmove.l %fpsr, %d0
  fmove.s 16(%sp), %fp0
  fmove.l %d0, %fpsr
  adda.l #24, %sp
  rts
.Lzero_unsigned_s:
  moveq #0, %d0
  move.l %d0, 16(%sp)
  fmove.s 16(%sp), %fp0
  adda.l #24, %sp
  rts
.size __m68k_strict_floatunsisf, .-__m68k_strict_floatunsisf
.globl __m68k_strict_floatunsidf
.type __m68k_strict_floatunsidf,@function
__m68k_strict_floatunsidf:
  suba.l #24, %sp
  move.l 28(%sp), %d0
  beq .Lzero_unsigned_d
  move.l #0x43300000, 0(%sp)
  move.l %d0, 4(%sp)
  move.l #0x43300000, 8(%sp)
  move.l #0, 12(%sp)
  fmove.d 0(%sp), %fp0
  fmove.d 8(%sp), %fp1
  fdsub.x %fp1, %fp0
  fmove.d %fp0, 16(%sp)
  fmove.l %fpsr, %d0
  fmove.d 16(%sp), %fp0
  fmove.l %d0, %fpsr
  adda.l #24, %sp
  rts
.Lzero_unsigned_d:
  moveq #0, %d0
  move.l %d0, 16(%sp)
  fmove.s 16(%sp), %fp0
  adda.l #24, %sp
  rts
.size __m68k_strict_floatunsidf, .-__m68k_strict_floatunsidf
.section .note.GNU-stack,"",@progbits

/* The integer classifier returns raw binary32 bits in D0. Merge the result
 * condition codes from the exact FP0 load with its exception and accrued
 * status, so the return transfer cannot erase the operation's flags. */
.text
.macro STATIC_INT_TO_FLOAT name, bits_helper
.globl \name
.type \name,@function
\name:
  suba.l #12, %sp
  move.l 16(%sp), %d0
  move.l %d0, 0(%sp)
  move.l 20(%sp), %d0
  move.l %d0, 4(%sp)
  jsr (\bits_helper@PLT,%pc)
  move.l %d0, 8(%sp)
  fmove.l %fpsr, %d1
  fmove.s 8(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x0f000000, %d0
  andi.l #0xf0ffffff, %d1
  or.l %d0, %d1
  fmove.l %d1, %fpsr
  adda.l #12, %sp
  rts
.size \name, .-\name
.endm
STATIC_INT_TO_FLOAT __m68k_strict_floatsisf_mode, __m68k_strict_floatsisf_mode_bits
STATIC_INT_TO_FLOAT __m68k_strict_floatunsisf_mode, __m68k_strict_floatunsisf_mode_bits
.section .note.GNU-stack,"",@progbits
