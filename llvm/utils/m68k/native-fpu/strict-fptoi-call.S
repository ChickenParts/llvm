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
.section .note.GNU-stack,"",@progbits
