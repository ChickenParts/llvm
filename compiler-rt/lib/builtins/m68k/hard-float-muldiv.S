/*===-- hard-float-muldiv.S - M68k Linux hard-float helpers ---------------===*
 *
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 * Finite, nonzero inputs use an extended-precision operation rounded toward
 * zero. If that operation is inexact, force the low significand bit to one.
 * FPSR is cleared immediately before the operation, so test AEXC.INEX (bit 3).
 * Restore the caller FPCR and prior FPSR, then round once to the result type.
 * This avoids double rounding for subnormal results. Special inputs use the
 * hardware operation directly so invalid and divide-by-zero are not lost.
 * The Linux hard ABI passes scalar operands on the stack and returns FP0.
 * A 68040 requires an OS unsupported-data handler for denormal operands.
 *===----------------------------------------------------------------------===*/

.text

/* The typed result is binary64, but FMOVE.D into FP0 can round its
 * significand again according to caller FPCR precision. Construct exact
 * extended bits in integer code and load those without changing FPCR. */
.macro FP64_RETURN
  move.l 24(%sp), 0(%sp)
  move.l 28(%sp), 4(%sp)
  lea 32(%sp), %a0
  move.l %a0, 8(%sp)
  jsr (__m68k_fp64_to_extended@PLT,%pc)
  fmove.x 32(%sp), %fp0
  move.l 20(%sp), %d0
  fmove.l %d0, %fpsr
.endm

.macro FP64_LOAD_SPECIAL
  move.l 68(%sp), 0(%sp)
  move.l 72(%sp), 4(%sp)
  lea 32(%sp), %a0
  move.l %a0, 8(%sp)
  jsr (__m68k_fp64_to_extended@PLT,%pc)
  move.l 76(%sp), 0(%sp)
  move.l 80(%sp), 4(%sp)
  lea 44(%sp), %a0
  move.l %a0, 8(%sp)
  jsr (__m68k_fp64_to_extended@PLT,%pc)
  fmove.x 32(%sp), %fp0
  fmove.x 44(%sp), %fp1
.endm

.globl __muldf3
.type __muldf3,@function
__muldf3:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #64, %sp
  .cfi_adjust_cfa_offset 64
  move.l 68(%sp), %d0
  andi.l #0x7ff00000, %d0
  cmpi.l #0x7ff00000, %d0
  beq .Lmul_special
  move.l 76(%sp), %d0
  andi.l #0x7ff00000, %d0
  cmpi.l #0x7ff00000, %d0
  beq .Lmul_special
  move.l 68(%sp), %d0
  andi.l #0x7fffffff, %d0
  or.l 72(%sp), %d0
  beq .Lmul_special
  move.l 76(%sp), %d0
  andi.l #0x7fffffff, %d0
  or.l 80(%sp), %d0
  beq .Lmul_special
  fmove.l %fpcr, %d0
  move.l %d0, 0(%sp)
  fmove.l %fpsr, %d1
  move.l %d1, 4(%sp)
  andi.l #0xffff000f, %d0
  ori.l #0x10, %d0
  fmove.l %d0, %fpcr
  fmove.d 68(%sp), %fp0
  fmove.d 76(%sp), %fp1
  moveq #0, %d0
  fmove.l %d0, %fpsr
  fmul.x %fp1, %fp0
  fmove.l %fpsr, %d1
  fmove.x %fp0, 8(%sp)
  btst #3, %d1
  beq .Lexact
  ori.l #1, 16(%sp)
.Lexact:
  fmove.x 8(%sp), %fp0
  move.l 0(%sp), %d0
  fmove.l %d0, %fpcr
  move.l 4(%sp), %d0
  fmove.l %d0, %fpsr
  fmove.d %fp0, 24(%sp)
  fmove.l %fpsr, %d0
  move.l %d0, 20(%sp)
  FP64_RETURN
  adda.l #64, %sp
  .cfi_adjust_cfa_offset -64
  rts

.Lmul_special:
  .cfi_adjust_cfa_offset 64
  FP64_LOAD_SPECIAL
  fmul.x %fp1, %fp0
  fmove.l %fpsr, %d0
  move.l %d0, 20(%sp)
  fmove.d %fp0, 24(%sp)
  FP64_RETURN
  adda.l #64, %sp
  .cfi_adjust_cfa_offset -64
  rts
  .cfi_endproc
.size __muldf3, .-__muldf3

.text
.globl __divdf3
.type __divdf3,@function
__divdf3:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #64, %sp
  .cfi_adjust_cfa_offset 64
  move.l 68(%sp), %d0
  andi.l #0x7ff00000, %d0
  cmpi.l #0x7ff00000, %d0
  beq .Ldiv_special
  move.l 76(%sp), %d0
  andi.l #0x7ff00000, %d0
  cmpi.l #0x7ff00000, %d0
  beq .Ldiv_special
  move.l 68(%sp), %d0
  andi.l #0x7fffffff, %d0
  or.l 72(%sp), %d0
  beq .Ldiv_special
  move.l 76(%sp), %d0
  andi.l #0x7fffffff, %d0
  or.l 80(%sp), %d0
  beq .Ldiv_special
  fmove.l %fpcr, %d0
  move.l %d0, 0(%sp)
  fmove.l %fpsr, %d1
  move.l %d1, 4(%sp)
  andi.l #0xffff000f, %d0
  ori.l #0x10, %d0
  fmove.l %d0, %fpcr
  fmove.d 68(%sp), %fp0
  fmove.d 76(%sp), %fp1
  moveq #0, %d0
  fmove.l %d0, %fpsr
  fdiv.x %fp1, %fp0
  fmove.l %fpsr, %d1
  fmove.x %fp0, 8(%sp)
  btst #3, %d1
  beq .Ldiv_exact
  ori.l #1, 16(%sp)
.Ldiv_exact:
  fmove.x 8(%sp), %fp0
  move.l 0(%sp), %d0
  fmove.l %d0, %fpcr
  move.l 4(%sp), %d0
  fmove.l %d0, %fpsr
  fmove.d %fp0, 24(%sp)
  fmove.l %fpsr, %d0
  move.l %d0, 20(%sp)
  FP64_RETURN
  adda.l #64, %sp
  .cfi_adjust_cfa_offset -64
  rts
.Ldiv_special:
  .cfi_adjust_cfa_offset 64
  FP64_LOAD_SPECIAL
  fdiv.x %fp1, %fp0
  fmove.l %fpsr, %d0
  move.l %d0, 20(%sp)
  fmove.d %fp0, 24(%sp)
  FP64_RETURN
  adda.l #64, %sp
  .cfi_adjust_cfa_offset -64
  rts
  .cfi_endproc
.size __divdf3, .-__divdf3

.text
.globl __mulsf3
.type __mulsf3,@function
__mulsf3:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #32, %sp
  .cfi_adjust_cfa_offset 32
  move.l 36(%sp), %d0
  andi.l #0x7f800000, %d0
  cmpi.l #0x7f800000, %d0
  beq .Lmulf_special
  move.l 40(%sp), %d0
  andi.l #0x7f800000, %d0
  cmpi.l #0x7f800000, %d0
  beq .Lmulf_special
  move.l 36(%sp), %d0
  andi.l #0x7fffffff, %d0
  beq .Lmulf_special
  move.l 40(%sp), %d0
  andi.l #0x7fffffff, %d0
  beq .Lmulf_special
  fmove.l %fpcr, %d0
  move.l %d0, 0(%sp)
  fmove.l %fpsr, %d1
  move.l %d1, 4(%sp)
  andi.l #0xffff000f, %d0
  ori.l #0x10, %d0
  fmove.l %d0, %fpcr
  fmove.s 36(%sp), %fp0
  fmove.s 40(%sp), %fp1
  moveq #0, %d0
  fmove.l %d0, %fpsr
  fmul.x %fp1, %fp0
  fmove.l %fpsr, %d1
  fmove.x %fp0, 8(%sp)
  btst #3, %d1
  beq .Lmulf_exact
  ori.l #1, 16(%sp)
.Lmulf_exact:
  fmove.x 8(%sp), %fp0
  move.l 0(%sp), %d0
  fmove.l %d0, %fpcr
  move.l 4(%sp), %d0
  fmove.l %d0, %fpsr
  fmove.s %fp0, 24(%sp)
  fmove.l %fpsr, %d0
  fmove.s 24(%sp), %fp0
  fmove.l %d0, %fpsr
  adda.l #32, %sp
  .cfi_adjust_cfa_offset -32
  rts

.Lmulf_special:
  .cfi_adjust_cfa_offset 32
  fmove.s 36(%sp), %fp0
  fmove.s 40(%sp), %fp1
  fmul.x %fp1, %fp0
  fmove.l %fpsr, %d0
  fmove.s %fp0, 24(%sp)
  fmove.s 24(%sp), %fp0
  fmove.l %d0, %fpsr
  adda.l #32, %sp
  .cfi_adjust_cfa_offset -32
  rts
  .cfi_endproc
.size __mulsf3, .-__mulsf3

.text
.globl __divsf3
.type __divsf3,@function
__divsf3:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  suba.l #32, %sp
  .cfi_adjust_cfa_offset 32
  move.l 36(%sp), %d0
  andi.l #0x7f800000, %d0
  cmpi.l #0x7f800000, %d0
  beq .Ldivf_special
  move.l 40(%sp), %d0
  andi.l #0x7f800000, %d0
  cmpi.l #0x7f800000, %d0
  beq .Ldivf_special
  move.l 36(%sp), %d0
  andi.l #0x7fffffff, %d0
  beq .Ldivf_special
  move.l 40(%sp), %d0
  andi.l #0x7fffffff, %d0
  beq .Ldivf_special
  fmove.l %fpcr, %d0
  move.l %d0, 0(%sp)
  fmove.l %fpsr, %d1
  move.l %d1, 4(%sp)
  andi.l #0xffff000f, %d0
  ori.l #0x10, %d0
  fmove.l %d0, %fpcr
  fmove.s 36(%sp), %fp0
  fmove.s 40(%sp), %fp1
  moveq #0, %d0
  fmove.l %d0, %fpsr
  fdiv.x %fp1, %fp0
  fmove.l %fpsr, %d1
  fmove.x %fp0, 8(%sp)
  btst #3, %d1
  beq .Ldivf_exact
  ori.l #1, 16(%sp)
.Ldivf_exact:
  fmove.x 8(%sp), %fp0
  move.l 0(%sp), %d0
  fmove.l %d0, %fpcr
  move.l 4(%sp), %d0
  fmove.l %d0, %fpsr
  fmove.s %fp0, 24(%sp)
  fmove.l %fpsr, %d0
  fmove.s 24(%sp), %fp0
  fmove.l %d0, %fpsr
  adda.l #32, %sp
  .cfi_adjust_cfa_offset -32
  rts
.Ldivf_special:
  .cfi_adjust_cfa_offset 32
  fmove.s 36(%sp), %fp0
  fmove.s 40(%sp), %fp1
  fdiv.x %fp1, %fp0
  fmove.l %fpsr, %d0
  fmove.s %fp0, 24(%sp)
  fmove.s 24(%sp), %fp0
  fmove.l %d0, %fpsr
  adda.l #32, %sp
  .cfi_adjust_cfa_offset -32
  rts
  .cfi_endproc
.size __divsf3, .-__divsf3

.section .note.GNU-stack,"",@progbits
