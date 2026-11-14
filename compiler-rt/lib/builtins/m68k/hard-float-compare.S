/*===-- hard-float-compare.S - M68k strict comparisons -------------------===*
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 * Return one of the bits 1, 2, 4, 8 for less, equal, greater, unordered.
 * FTST detects NaNs without raising invalid for quiet NaNs. FCMP is only used
 * for ordered operands or when a signaling comparison must raise invalid.
 *===----------------------------------------------------------------------===*/

.text
.globl __m68k_cmpdf2
.type __m68k_cmpdf2,@function
__m68k_cmpdf2:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  fmove.d 4(%sp), %fp0
  fmove.d 12(%sp), %fp1
  ftst.x %fp0
  fsun %d0
  ftst.x %fp1
  fsun %d1
  or.b %d1, %d0
  bne .Lunordered0
  fcmp.x %fp1, %fp0
  fsolt %d0
  tst.b %d0
  bne .Lless0
  fseq %d0
  tst.b %d0
  bne .Lequal0
  moveq #4, %d0
  rts
.Lless0:
  moveq #1, %d0
  rts
.Lequal0:
  moveq #2, %d0
  rts
.Lunordered0:

  moveq #8, %d0
  rts
  .cfi_endproc
.size __m68k_cmpdf2, .-__m68k_cmpdf2

.text
.globl __m68k_cmpsdf2
.type __m68k_cmpsdf2,@function
__m68k_cmpsdf2:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  fmove.d 4(%sp), %fp0
  fmove.d 12(%sp), %fp1
  ftst.x %fp0
  fsun %d0
  ftst.x %fp1
  fsun %d1
  or.b %d1, %d0
  bne .Lunordered1
  fcmp.x %fp1, %fp0
  fsolt %d0
  tst.b %d0
  bne .Lless1
  fseq %d0
  tst.b %d0
  bne .Lequal1
  moveq #4, %d0
  rts
.Lless1:
  moveq #1, %d0
  rts
.Lequal1:
  moveq #2, %d0
  rts
.Lunordered1:
  fcmp.x %fp1, %fp0
  moveq #8, %d0
  rts
  .cfi_endproc
.size __m68k_cmpsdf2, .-__m68k_cmpsdf2

.text
.globl __m68k_cmpsf2
.type __m68k_cmpsf2,@function
__m68k_cmpsf2:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  fmove.s 4(%sp), %fp0
  fmove.s 8(%sp), %fp1
  ftst.x %fp0
  fsun %d0
  ftst.x %fp1
  fsun %d1
  or.b %d1, %d0
  bne .Lunordered2
  fcmp.x %fp1, %fp0
  fsolt %d0
  tst.b %d0
  bne .Lless2
  fseq %d0
  tst.b %d0
  bne .Lequal2
  moveq #4, %d0
  rts
.Lless2:
  moveq #1, %d0
  rts
.Lequal2:
  moveq #2, %d0
  rts
.Lunordered2:

  moveq #8, %d0
  rts
  .cfi_endproc
.size __m68k_cmpsf2, .-__m68k_cmpsf2

.text
.globl __m68k_cmpssf2
.type __m68k_cmpssf2,@function
__m68k_cmpssf2:
  .cfi_startproc simple
  .cfi_return_column 24
  .cfi_def_cfa 15, 4
  .cfi_offset 24, -4
  fmove.s 4(%sp), %fp0
  fmove.s 8(%sp), %fp1
  ftst.x %fp0
  fsun %d0
  ftst.x %fp1
  fsun %d1
  or.b %d1, %d0
  bne .Lunordered3
  fcmp.x %fp1, %fp0
  fsolt %d0
  tst.b %d0
  bne .Lless3
  fseq %d0
  tst.b %d0
  bne .Lequal3
  moveq #4, %d0
  rts
.Lless3:
  moveq #1, %d0
  rts
.Lequal3:
  moveq #2, %d0
  rts
.Lunordered3:
  fcmp.x %fp1, %fp0
  moveq #8, %d0
  rts
  .cfi_endproc
.size __m68k_cmpssf2, .-__m68k_cmpssf2

.section .note.GNU-stack,"",@progbits
