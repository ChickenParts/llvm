| SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
| Direct syscall 152 wrapper: returns previous 0/-1, or -99 on syscall error.
.section __TEXT,__text
.globl _probe_setprivexec
_probe_setprivexec:
  move.l (4,%sp),%d1
  move.l #152,%d0
  trap #4
  bcc .Lok
  moveq #-99,%d0
.Lok:
  rts
| Execute the real vfork syscall, with a stack-free child.  The child checks
| the reset flag and exits without returning into a potentially shared stack.
.globl _probe_vfork
_probe_vfork:
  move.l #66,%d0
  trap #4
  bcs .Lvfork_error
  tst.l %d1
  beq .Lvfork_parent
  moveq #0,%d1
  move.l #152,%d0
  trap #4
  bcs .Lvfork_child_fail
  tst.l %d0
  bne .Lvfork_child_fail
  moveq #0,%d1
  bra .Lvfork_exit
.Lvfork_child_fail:
  moveq #1,%d1
.Lvfork_exit:
  moveq #1,%d0
  trap #4
  illegal
.Lvfork_error:
  moveq #-1,%d0
.Lvfork_parent:
  rts
