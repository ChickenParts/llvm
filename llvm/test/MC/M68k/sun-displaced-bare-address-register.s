# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s | FileCheck %s

# The optional unprefixed register spelling remains valid with an explicit
# displacement and matches its canonical %register form byte for byte.
# CHECK: encoding: [0x20,0x28,0x00,0x04]
move.l 4(a0),d0
# CHECK: encoding: [0x20,0x28,0x00,0x04]
move.l 4(%a0),%d0
# CHECK: encoding: [0x20,0x29,0x00,0x04]
move.l 4(a1),d0
# CHECK: encoding: [0x20,0x2f,0x00,0x04]
move.l 4(a7),d0
# CHECK: encoding: [0x20,0x2f,0x00,0x04]
move.l 4(sp),d0
