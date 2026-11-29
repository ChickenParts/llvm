/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
.data
.balign 4
.globl source_calls, observe_calls
source_calls: .long 0
observe_calls: .long 0
.balign 4
clobber_fp0: .long 0x40000000, 0xc0000000, 0
.text
.globl source32
source32:
  addq.l #1, (source_calls)
  move.l 4(%sp), -(%sp)
  jsr (__m68k_strict_rawsf_to_fp_exact@PLT,%pc)
  adda.l #4, %sp
  rts
.globl source64
source64:
  addq.l #1, (source_calls)
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr (__m68k_strict_rawdf_to_fp_exact@PLT,%pc)
  adda.l #8, %sp
  rts
.globl observe
observe:
  addq.l #1, (observe_calls)
  lea (clobber_fp0), %a0
  fmovem.x (%a0), %fp0
  rts
.macro WRAP32 name, target
.globl \name
\name:
  move.l 4(%sp), -(%sp)
  jsr (\target@PLT,%pc)
  adda.l #4, %sp
  move.l 8(%sp), %a0
  fmovem.x %fp0, (%a0)
  rts
.endm
.macro WRAP64 name, target
.globl \name
\name:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr (\target@PLT,%pc)
  adda.l #8, %sp
  move.l 12(%sp), %a0
  fmovem.x %fp0, (%a0)
  rts
.endm
WRAP32 capture_ir32, reuse32
WRAP64 capture_ir64, reuse64
WRAP32 capture_c32, c_reuse32
WRAP64 capture_c64, c_reuse64
WRAP32 capture_original32, c_original32
WRAP32 capture_multi_ir32, multi32
WRAP32 capture_multi_c32, c_multi32
.section .note.GNU-stack,"",@progbits
