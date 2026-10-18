# RUN: llvm-mc -triple=m68k-next-nextstep -show-encoding %s \
# RUN:   | FileCheck %s

# Generic MOVE/ADD/SUB immediates accept values that fit as either a signed
# value or an unsigned bit pattern. Logical immediates keep the same policy.
# CHECK: move.b #-128, %d0
move.b #-128,%d0
# CHECK: move.b #255, %d1
move.b #255,%d1
# CHECK: add.w #-32768, %d2
add.w #-32768,%d2
# CHECK: sub.w #65535, %d3
sub.w #65535,%d3
# CHECK: moveq #255, %d7
moveq #255,%d7
# CHECK: link.w %a2, #65535
link.w %a2,#65535
# CHECK: link.l %a1, #4294967295
link.l %a1,#4294967295
# CHECK: eori.l #4294967295, %d4
eor.l #4294967295,%d4
# CHECK: and.w #65535, %d5
and.w #65535,%d5
