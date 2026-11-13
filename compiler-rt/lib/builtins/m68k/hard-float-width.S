/*===-- hard-float-width.S - Strict M68k floating width conversions -------===*
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 * The integer helper writes exact binary64 bits and raises any SNAN exception.
 * Return the quiet result in FP0, preserving operation status across the load
 * while taking condition codes from the returned value.
 *===----------------------------------------------------------------------===*/
.text
.globl __m68k_strict_extsfdf_bits
.type __m68k_strict_extsfdf_bits,@function
__m68k_strict_extsfdf_bits:
  suba.l #16, %sp
  move.l 20(%sp), %d0
  move.l %d0, 0(%sp)
  lea 8(%sp), %a0
  move.l %a0, 4(%sp)
  jsr (__m68k_strict_extsfdf_words@PLT,%pc)
  fmove.l %fpsr, %d1
  fmove.d 8(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x0f000000, %d0
  andi.l #0xf0ffffff, %d1
  or.l %d0, %d1
  fmove.l %d1, %fpsr
  adda.l #16, %sp
  rts
.size __m68k_strict_extsfdf_bits, .-__m68k_strict_extsfdf_bits
.section .note.GNU-stack,"",@progbits
