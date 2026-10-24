# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s | FileCheck %s

# Native NeXT libc thread locks test the byte stored at a0.
# CHECK: encoding: [0x4a,0x10]
tstb a0@
