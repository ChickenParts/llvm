# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s \
# RUN:   | FileCheck %s

# Reassemble the Sun syntax printed for explicit full-format widths. Retaining
# the width suffix is required for small forced-word and forced-long fields.
# CHECK: jmp pc@(6:w,%d0:l)
# CHECK-SAME: encoding: [0x4e,0xfb,0x09,0x20,0x00,0x06]
jmp pc@(6:w,%d0:l)
# CHECK: jmp pc@(6:l,%d1:w:4)
# CHECK-SAME: encoding: [0x4e,0xfb,0x15,0x30,0x00,0x00,0x00,0x06]
jmp pc@(6:l,%d1:w:4)
# CHECK: move.w pc@(6:w,%d0:l:2), %d6
# CHECK-SAME: encoding: [0x3c,0x3b,0x0b,0x20,0x00,0x06]
move.w pc@(6:w,%d0:l:2),%d6
# CHECK: move.w pc@(6:l,%d1:w:4), %d6
# CHECK-SAME: encoding: [0x3c,0x3b,0x15,0x30,0x00,0x00,0x00,0x06]
move.w pc@(6:l,%d1:w:4),%d6
