/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
.data
.balign 4
.globl replacement_high, replacement_low, observed_high, observed_low
.globl capture_count, mutate_count, observed_int
replacement_high: .long 0
replacement_low: .long 0
observed_high: .long 0
observed_low: .long 0
capture_count: .long 0
mutate_count: .long 0
observed_int: .long 0
saved_pointer: .long 0
clobber_fp0: .long 0x40000000, 0xc0000000, 0
.text
.globl capture32
capture32:
  addq.l #1, (capture_count)
  move.l 4(%sp), %a0
  move.l %a0, (saved_pointer)
  move.l (%a0), %d0
  move.l %d0, (observed_high)
  lea (clobber_fp0), %a0
  fmovem.x (%a0), %fp0
  rts
.globl capture64
capture64:
  addq.l #1, (capture_count)
  move.l 4(%sp), %a0
  move.l %a0, (saved_pointer)
  move.l (%a0), %d0
  move.l %d0, (observed_high)
  move.l 4(%a0), %d0
  move.l %d0, (observed_low)
  lea (clobber_fp0), %a0
  fmovem.x (%a0), %fp0
  rts
.globl mutate32
mutate32:
  addq.l #1, (mutate_count)
  move.l (saved_pointer), %a0
  move.l (replacement_high), %d0
  move.l %d0, (%a0)
  lea (clobber_fp0), %a0
  fmovem.x (%a0), %fp0
  rts
.globl mutate64
mutate64:
  addq.l #1, (mutate_count)
  move.l (saved_pointer), %a0
  move.l (replacement_high), %d0
  move.l %d0, (%a0)
  move.l (replacement_low), %d0
  move.l %d0, 4(%a0)
  lea (clobber_fp0), %a0
  fmovem.x (%a0), %fp0
  rts
.globl observe32
observe32:
  move.l 4(%sp), -(%sp)
  jsr (capture32@PLT,%pc)
  adda.l #4, %sp
  jmp (mutate32@PLT,%pc)
.globl record
record:
  move.l 4(%sp), %d0
  move.l %d0, (observed_int)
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
WRAP32 capture_ir32, escaped32
WRAP64 capture_ir64, escaped64
WRAP32 capture_c32, c_alias32
WRAP64 capture_c64, c_alias64
.globl capture_original32
capture_original32:
  move.l 8(%sp), -(%sp)
  move.l 8(%sp), -(%sp)
  jsr (c_alias_original@PLT,%pc)
  adda.l #8, %sp
  move.l 12(%sp), %a0
  fmovem.x %fp0, (%a0)
  rts
.section .note.GNU-stack,"",@progbits
