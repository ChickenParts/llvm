; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
;
; Minimal startup and Unix syscall wrappers written from documented ABI facts.
; NeXT Unix syscalls use trap 4, D0 = number, D1 onward = arguments.
; The C smoke program has no argc/argv, SDK, libc, or pointer-return dependency.

.section __TEXT,__text
.globl _start
_start:
  jsr _main
  move.l %d0, %d1
  move.l #1, %d0
  trap #4
  ; Successful exit never returns. Make a failed exit visibly fault.
  illegal

.globl _next_write
_next_write:
  move.l %d2, -(%sp)
  move.l %d3, -(%sp)
  move.l (12,%sp), %d1
  move.l (16,%sp), %d2
  move.l (20,%sp), %d3
  move.l #4, %d0
  trap #4
  bcc .Lwrite_done
  move.l #-1, %d0
.Lwrite_done:
  move.l (%sp)+, %d3
  move.l (%sp)+, %d2
  rts
