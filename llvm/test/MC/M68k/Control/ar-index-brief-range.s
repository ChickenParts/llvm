; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s

; ARII currently has only a brief displacement encoding. Reject constants
; outside its signed-byte range instead of silently truncating them.
; CHECK-COUNT-5: error: invalid operand for instruction
jmp (128,%a0,%d1.w)
jmp (-129,%a7,%d1.w)
lea (128,%a0,%d1.w),%a1
lea (-129,%a7,%d1.w),%a1
move.l (128,%a0,%d1.w),%d0
