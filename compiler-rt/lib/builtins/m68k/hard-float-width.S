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
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #16, %sp
  .cfi_adjust_cfa_offset 16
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
  .cfi_adjust_cfa_offset -16
  rts
  .cfi_endproc
.size __m68k_strict_extsfdf_bits, .-__m68k_strict_extsfdf_bits

/* Return the rounded, quiet binary32 result in FP0, retaining the operation's
 * status across the final data transfer and taking CC from the result. */
.globl __m68k_strict_truncdfsf_bits
.type __m68k_strict_truncdfsf_bits,@function
__m68k_strict_truncdfsf_bits:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #16, %sp
  .cfi_adjust_cfa_offset 16
  move.l 20(%sp), 0(%sp)
  move.l 24(%sp), 4(%sp)
  move.l 28(%sp), 8(%sp)
  jsr (__m68k_strict_truncdfsf_word@PLT,%pc)
  move.l %d0, 0(%sp)
  fmove.l %fpsr, %d1
  fmove.s 0(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x0f000000, %d0
  andi.l #0xf0ffffff, %d1
  or.l %d0, %d1
  fmove.l %d1, %fpsr
  adda.l #16, %sp
  .cfi_adjust_cfa_offset -16
  rts
  .cfi_endproc
.size __m68k_strict_truncdfsf_bits, .-__m68k_strict_truncdfsf_bits

.globl __m68k_strict_addsf_bits
.type __m68k_strict_addsf_bits,@function
__m68k_strict_addsf_bits:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #16, %sp
  .cfi_adjust_cfa_offset 16
  move.l 20(%sp), 0(%sp)
  move.l 24(%sp), 4(%sp)
  move.l 28(%sp), 8(%sp)
  move.l 32(%sp), 12(%sp)
  jsr (__m68k_strict_addsf_word@PLT,%pc)
  move.l %d0, 0(%sp)
  fmove.l %fpsr, %d1
  fmove.s 0(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x0f000000, %d0
  andi.l #0xf0ffffff, %d1
  or.l %d0, %d1
  fmove.l %d1, %fpsr
  adda.l #16, %sp
  .cfi_adjust_cfa_offset -16
  rts
  .cfi_endproc
.size __m68k_strict_addsf_bits, .-__m68k_strict_addsf_bits

.globl __m68k_strict_adddf_bits
.type __m68k_strict_adddf_bits,@function
__m68k_strict_adddf_bits:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #40, %sp
  .cfi_adjust_cfa_offset 40
  move.l 44(%sp), 0(%sp)
  move.l 48(%sp), 4(%sp)
  move.l 52(%sp), 8(%sp)
  move.l 56(%sp), 12(%sp)
  move.l 60(%sp), 16(%sp)
  move.l 64(%sp), 20(%sp)
  lea 28(%sp), %a0
  move.l %a0, 24(%sp)
  jsr (__m68k_strict_adddf_extended@PLT,%pc)
  fmove.l %fpsr, %d1
  fmove.x 28(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x0f000000, %d0
  andi.l #0xf0ffffff, %d1
  or.l %d0, %d1
  fmove.l %d1, %fpsr
  adda.l #40, %sp
  .cfi_adjust_cfa_offset -40
  rts
  .cfi_endproc
.size __m68k_strict_adddf_bits, .-__m68k_strict_adddf_bits

.globl __m68k_strict_muldivsf_bits
.type __m68k_strict_muldivsf_bits,@function
__m68k_strict_muldivsf_bits:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #16, %sp
  .cfi_adjust_cfa_offset 16
  move.l 20(%sp), 0(%sp)
  move.l 24(%sp), 4(%sp)
  move.l 28(%sp), 8(%sp)
  move.l 32(%sp), 12(%sp)
  jsr (__m68k_strict_muldivsf_word@PLT,%pc)
  move.l %d0, 0(%sp)
  fmove.l %fpsr, %d1
  fmove.s 0(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x0f000000, %d0
  andi.l #0xf0ffffff, %d1
  or.l %d0, %d1
  fmove.l %d1, %fpsr
  adda.l #16, %sp
  .cfi_adjust_cfa_offset -16
  rts
  .cfi_endproc
.size __m68k_strict_muldivsf_bits, .-__m68k_strict_muldivsf_bits

.globl __m68k_strict_muldivdf_bits
.type __m68k_strict_muldivdf_bits,@function
__m68k_strict_muldivdf_bits:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #40, %sp
  .cfi_adjust_cfa_offset 40
  move.l 44(%sp), 0(%sp)
  move.l 48(%sp), 4(%sp)
  move.l 52(%sp), 8(%sp)
  move.l 56(%sp), 12(%sp)
  move.l 60(%sp), 16(%sp)
  move.l 64(%sp), 20(%sp)
  lea 28(%sp), %a0
  move.l %a0, 24(%sp)
  jsr (__m68k_strict_muldivdf_extended@PLT,%pc)
  fmove.l %fpsr, %d1
  fmove.x 28(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x0f000000, %d0
  andi.l #0xf0ffffff, %d1
  or.l %d0, %d1
  fmove.l %d1, %fpsr
  adda.l #40, %sp
  .cfi_adjust_cfa_offset -40
  rts
  .cfi_endproc
.size __m68k_strict_muldivdf_bits, .-__m68k_strict_muldivdf_bits

.globl __m68k_strict_sqrtsf_bits
.type __m68k_strict_sqrtsf_bits,@function
__m68k_strict_sqrtsf_bits:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #12, %sp
  .cfi_adjust_cfa_offset 12
  move.l 16(%sp), 0(%sp)
  move.l 20(%sp), 4(%sp)
  jsr (__m68k_strict_sqrtsf_word@PLT,%pc)
  move.l %d0, 8(%sp)
  fmove.l %fpsr, %d1
  fmove.s 8(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x0f000000, %d0
  andi.l #0xf0ffffff, %d1
  or.l %d0, %d1
  fmove.l %d1, %fpsr
  adda.l #12, %sp
  .cfi_adjust_cfa_offset -12
  rts
  .cfi_endproc
.size __m68k_strict_sqrtsf_bits, .-__m68k_strict_sqrtsf_bits

.globl __m68k_strict_sqrtdf_bits
.type __m68k_strict_sqrtdf_bits,@function
__m68k_strict_sqrtdf_bits:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #28, %sp
  .cfi_adjust_cfa_offset 28
  move.l 32(%sp), 0(%sp)
  move.l 36(%sp), 4(%sp)
  move.l 40(%sp), 8(%sp)
  lea 16(%sp), %a0
  move.l %a0, 12(%sp)
  jsr (__m68k_strict_sqrtdf_extended@PLT,%pc)
  fmove.l %fpsr, %d1
  fmove.x 16(%sp), %fp0
  fmove.l %fpsr, %d0
  andi.l #0x0f000000, %d0
  andi.l #0xf0ffffff, %d1
  or.l %d0, %d1
  fmove.l %d1, %fpsr
  adda.l #28, %sp
  .cfi_adjust_cfa_offset -28
  rts
  .cfi_endproc
.size __m68k_strict_sqrtdf_bits, .-__m68k_strict_sqrtdf_bits

/* Materialize an already-computed, quiet result without changing its status. */
.globl __m68k_strict_rawsf_to_fp
.type __m68k_strict_rawsf_to_fp,@function
__m68k_strict_rawsf_to_fp:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  fmove.l %fpsr, %d0
  fmove.s 4(%sp), %fp0
  fmove.l %d0, %fpsr
  rts
  .cfi_endproc
.size __m68k_strict_rawsf_to_fp, .-__m68k_strict_rawsf_to_fp

.globl __m68k_strict_rawdf_to_fp
.type __m68k_strict_rawdf_to_fp,@function
__m68k_strict_rawdf_to_fp:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #28, %sp
  .cfi_adjust_cfa_offset 28
  fmove.l %fpsr, %d0
  move.l %d0, 24(%sp)
  move.l 32(%sp), 0(%sp)
  move.l 36(%sp), 4(%sp)
  lea 12(%sp), %a0
  move.l %a0, 8(%sp)
  jsr (__m68k_fp64_to_extended@PLT,%pc)
  fmove.x 12(%sp), %fp0
  move.l 24(%sp), %d0
  fmove.l %d0, %fpsr
  adda.l #28, %sp
  .cfi_adjust_cfa_offset -28
  rts
  .cfi_endproc
.size __m68k_strict_rawdf_to_fp, .-__m68k_strict_rawdf_to_fp
/* Exact FP0 return, including an sNaN, without touching FPCR or FPSR. */
.globl __m68k_strict_rawsf_to_fp_exact
.type __m68k_strict_rawsf_to_fp_exact,@function
__m68k_strict_rawsf_to_fp_exact:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #20, %sp
  .cfi_adjust_cfa_offset 20
  move.l 24(%sp), 0(%sp)
  lea 8(%sp), %a0
  move.l %a0, 4(%sp)
  jsr (__m68k_fp32_to_extended@PLT,%pc)
  fmovem.x 8(%sp), %fp0
  adda.l #20, %sp
  .cfi_adjust_cfa_offset -20
  rts
  .cfi_endproc
.size __m68k_strict_rawsf_to_fp_exact, .-__m68k_strict_rawsf_to_fp_exact

.globl __m68k_strict_rawdf_to_fp_exact
.type __m68k_strict_rawdf_to_fp_exact,@function
__m68k_strict_rawdf_to_fp_exact:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #24, %sp
  .cfi_adjust_cfa_offset 24
  move.l 28(%sp), 0(%sp)
  move.l 32(%sp), 4(%sp)
  lea 12(%sp), %a0
  move.l %a0, 8(%sp)
  jsr (__m68k_fp64_to_extended@PLT,%pc)
  fmovem.x 12(%sp), %fp0
  adda.l #24, %sp
  .cfi_adjust_cfa_offset -24
  rts
  .cfi_endproc
.size __m68k_strict_rawdf_to_fp_exact, .-__m68k_strict_rawdf_to_fp_exact

.section .note.GNU-stack,"",@progbits
