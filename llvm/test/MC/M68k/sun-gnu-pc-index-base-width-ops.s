# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s \
# RUN:   | FileCheck %s
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj %s \
# RUN:   -o %t.o
# RUN: llvm-objdump -d --mcpu=M68020 %t.o | FileCheck %s --check-prefix=DIS

# Full-format explicit base widths are available on the existing PC-index
# source families, with the operation's normal effective-address encoding.
# CHECK: lea pc@(6:w,%d0:l), %a0
# CHECK-SAME: encoding: [0x41,0xfb,0x09,0x20,0x00,0x06]
lea pc@(6:w,d0),a0
# CHECK: pea pc@(6:w,%d0:l)
# CHECK-SAME: encoding: [0x48,0x7b,0x09,0x20,0x00,0x06]
pea pc@(6:w,d0)
# CHECK: jsr pc@(6:w,%d0:l)
# CHECK-SAME: encoding: [0x4e,0xbb,0x09,0x20,0x00,0x06]
jsr pc@(6:w,d0)
# CHECK: adda.w pc@(6:w,%d0:l), %a0
# CHECK-SAME: encoding: [0xd0,0xfb,0x09,0x20,0x00,0x06]
adda.w pc@(6:w,d0),a0

# MOVE accepts PC-indexed operands as a source for byte, word and long values,
# both to registers and to memory.
# CHECK: move.b pc@(6:w,%d0:l), %d0
# CHECK-SAME: encoding: [0x10,0x3b,0x09,0x20,0x00,0x06]
move.b pc@(6:w,d0),d0
# CHECK: move.w pc@(6:w,%d0:l), %a0
# CHECK-SAME: encoding: [0x30,0x7b,0x09,0x20,0x00,0x06]
move.w pc@(6:w,d0),a0
# CHECK: move.l pc@(6:w,%d0:l), %d0
# CHECK-SAME: encoding: [0x20,0x3b,0x09,0x20,0x00,0x06]
move.l pc@(6:w,d0),d0
# CHECK: move.l pc@(6:w,%d0:l), (%a0)+
# CHECK-SAME: encoding: [0x20,0xfb,0x09,0x20,0x00,0x06]
move.l pc@(6:w,d0),(%a0)+

# DIS: lea pc@(6:w,%d0:l), %a0
# DIS: pea pc@(6:w,%d0:l)
# DIS: jsr pc@(6:w,%d0:l)
# DIS: adda.w pc@(6:w,%d0:l), %a0
# DIS: move.b pc@(6:w,%d0:l), %d0
# DIS: move.w pc@(6:w,%d0:l), %a0
# DIS: move.l pc@(6:w,%d0:l), %d0
# DIS: move.l pc@(6:w,%d0:l), (%a0)+
