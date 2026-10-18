# RUN: llvm-mc -triple=m68k-next-nextstep -show-encoding %s \
# RUN:   | FileCheck %s
# RUN: llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t.o

# Forward .set and .equ values are accepted when they fit the encoded width.
# CHECK: move.w #late_word, %d0
move.w #late_word,%d0
# CHECK: add.w #late_negative, %d1
add.w #late_negative,%d1
# CHECK: moveq #late_byte, %d2
moveq #late_byte,%d2
# CHECK: link.w %a3, #late_link_word
link.w %a3,#late_link_word
# CHECK: link.l %a4, #late_link_long
link.l %a4,#late_link_long
# CHECK: ori.w #late_status, %sr
ori.w #late_status,%sr
.set late_word,65535
.equ late_negative,-32768
.set late_byte,255
.equ late_link_word,-32768
.set late_link_long,4294967295
.set late_status,65535
# CHECK: late_word = 65535
# CHECK: late_negative = -32768
# CHECK: late_byte = 255
# CHECK: late_link_word = -32768
# CHECK: late_link_long = 4294967295
# CHECK: late_status = 65535
