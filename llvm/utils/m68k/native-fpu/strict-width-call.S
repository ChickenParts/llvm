/* Observe FPSR before copying a strict widening result out of FP0.
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 */
.text
.macro WIDEN_WRAPPER name, target
.globl \name
.type \name,@function
\name:
  move.l 4(%sp), -(%sp)
  jsr \target
  addq.l #4, %sp
  fmove.l %fpsr, %d0
  move.l 12(%sp), %a0
  move.l %d0, (%a0)
  move.l 8(%sp), %a0
  fmove.d %fp0, (%a0)
  rts
.size \name, .-\name
.endm
WIDEN_WRAPPER call_strict_fpext, strict_fpext
WIDEN_WRAPPER call_strict_fpext_loaded, strict_fpext_loaded
.globl call_strict_fpext_unused
.type call_strict_fpext_unused,@function
call_strict_fpext_unused:
  move.l 4(%sp), -(%sp)
  jsr strict_fpext_unused
  addq.l #4, %sp
  rts
.size call_strict_fpext_unused, .-call_strict_fpext_unused
.globl call_strict_fpext_then_fptosi
.type call_strict_fpext_then_fptosi,@function
call_strict_fpext_then_fptosi:
  move.l 4(%sp), -(%sp)
  jsr strict_fpext_then_fptosi
  addq.l #4, %sp
  rts
.size call_strict_fpext_then_fptosi, .-call_strict_fpext_then_fptosi
.globl width_clear_fpsr
.type width_clear_fpsr,@function
width_clear_fpsr:
  moveq #0, %d0
  fmove.l %d0, %fpsr
  rts
.size width_clear_fpsr, .-width_clear_fpsr
.section .note.GNU-stack,"",@progbits
