# RUN: llvm-mc -triple=m68k -mcpu=M68020 -m68k-register-prefix-optional \
# RUN:   -show-encoding %s | FileCheck %s

# CHECK: encoding: [0x30,0x01]
move.w d1,d0
