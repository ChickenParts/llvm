/* Pass raw double words as the stack ABI without executing an FPU move.
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 */
.text
.macro WRAP name, target
.globl \name
.type \name,@function
\name:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr \target
  addq.l #8, %sp
  rts
.size \name, .-\name
.endm
WRAP call_fptosi, strict_fptosi
WRAP call_fptoui, strict_fptoui
WRAP call_fptosi_unused, strict_fptosi_unused
WRAP call_fptoi_double_multi, strict_fptoi_double_multi
.macro WRAP_FLOAT name, target
.globl \name
.type \name,@function
\name:
  move.l 4(%sp), -(%sp)
  jsr \target
  addq.l #4, %sp
  rts
.size \name, .-\name
.endm
WRAP_FLOAT call_fptosi_float, strict_fptosi_float
WRAP_FLOAT call_fptoui_float, strict_fptoui_float
WRAP_FLOAT call_fptoi_float_multi, strict_fptoi_float_multi
.globl call_fptoi_float_select
.type call_fptoi_float_select,@function
call_fptoi_float_select:
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  jsr strict_fptoi_float_select
  adda.l #12, %sp
  rts
.size call_fptoi_float_select, .-call_fptoi_float_select
.globl call_fptoi_graph_loop
.type call_fptoi_graph_loop,@function
call_fptoi_graph_loop:
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  jsr strict_fptoi_graph_loop
  adda.l #12, %sp
  rts
.size call_fptoi_graph_loop, .-call_fptoi_graph_loop
.globl call_fptoi_observe
.type call_fptoi_observe,@function
call_fptoi_observe:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_fptoi_observe
  addq.l #8, %sp
  rts
.size call_fptoi_observe, .-call_fptoi_observe
.globl call_fptoi_freeze_float
.type call_fptoi_freeze_float,@function
call_fptoi_freeze_float:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr strict_fptoi_freeze_float
  addq.l #8, %sp
  rts
.size call_fptoi_freeze_float, .-call_fptoi_freeze_float
.globl call_fptoi_freeze_double
.type call_fptoi_freeze_double,@function
call_fptoi_freeze_double:
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  jsr strict_fptoi_freeze_double
  adda.l #12, %sp
  rts
.size call_fptoi_freeze_double, .-call_fptoi_freeze_double
.globl call_fptoi_float_phi
.type call_fptoi_float_phi,@function
call_fptoi_float_phi:
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  move.l 12(%sp), -(%sp)
  jsr strict_fptoi_float_phi
  adda.l #12, %sp
  rts
.size call_fptoi_float_phi, .-call_fptoi_float_phi
.globl call_fptoi_double_select
.type call_fptoi_double_select,@function
call_fptoi_double_select:
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  jsr strict_fptoi_double_select
  adda.l #20, %sp
  rts
.size call_fptoi_double_select, .-call_fptoi_double_select
.globl call_fptoi_double_phi
.type call_fptoi_double_phi,@function
call_fptoi_double_phi:
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  move.l 20(%sp), -(%sp)
  jsr strict_fptoi_double_phi
  adda.l #20, %sp
  rts
.size call_fptoi_double_phi, .-call_fptoi_double_phi
.globl clear_fpsr
.type clear_fpsr,@function
clear_fpsr:
  moveq #0, %d0
  fmove.l %d0, %fpsr
  rts
.size clear_fpsr, .-clear_fpsr
.globl phi_left
.type phi_left,@function
phi_left:
  rts
.size phi_left, .-phi_left
.globl phi_right
.type phi_right,@function
phi_right:
  rts
.size phi_right, .-phi_right
.section .note.GNU-stack,"",@progbits
