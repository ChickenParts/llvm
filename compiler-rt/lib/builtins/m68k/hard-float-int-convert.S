/*===-- hard-float-int-convert.S - M68k strict integer conversions ---------===*
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *===----------------------------------------------------------------------===*/
.text
.macro DYNAMIC_INT_TO_FLOAT name, helper
.globl \name
.type \name,@function
\name:
  suba.l #8, %sp
  move.l 12(%sp), %d0
  move.l %d0, 0(%sp)
  jsr (\helper@PLT,%pc)
  move.l %d0, 4(%sp)
  fmove.l %fpsr, %d1
  fmove.s 4(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x0f000000, %d0
  andi.l #0xf0ffffff, %d1
  or.l %d0, %d1
  fmove.l %d1, %fpsr
  adda.l #8, %sp
  rts
.size \name, .-\name
.endm
DYNAMIC_INT_TO_FLOAT __m68k_strict_floatsisf, __m68k_strict_floatsisf_dynamic_bits
DYNAMIC_INT_TO_FLOAT __m68k_strict_floatunsisf, __m68k_strict_floatunsisf_dynamic_bits

.macro INT_TO_DOUBLE name, helper
.globl \name
.type \name,@function
\name:
  suba.l #20, %sp
  move.l 24(%sp), 0(%sp)
  lea 8(%sp), %a0
  move.l %a0, 4(%sp)
  jsr (\helper@PLT,%pc)
  fmove.l %fpsr, %d1
  fmove.x 8(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x0f000000, %d0
  andi.l #0xf0ffffff, %d1
  or.l %d0, %d1
  fmove.l %d1, %fpsr
  adda.l #20, %sp
  rts
.size \name, .-\name
.endm
INT_TO_DOUBLE __m68k_strict_floatsidf, __m68k_strict_floatsidf_extended
INT_TO_DOUBLE __m68k_strict_floatunsidf, __m68k_strict_floatunsidf_extended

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
