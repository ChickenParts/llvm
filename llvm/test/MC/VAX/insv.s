# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s
# RUN: echo '0xf0 0x51 0x00 0x20 0x52' | llvm-mc -triple=vax-unknown-elf -disassemble | FileCheck %s --check-prefix=DIS
insv %r1, $0, $32, %r2
# CHECK: encoding: [0xf0,0x51,0x00,0x20,0x52]
# DIS: insv %r1, $0, $32, %r2
insv -4(%fp), $0, $32, %r2
# CHECK: encoding: [0xf0,0xad,0xfc,0x00,0x20,0x52]
insv %r1, $0, $32, -4(%fp)
# CHECK: encoding: [0xf0,0x51,0x00,0x20,0xad,0xfc]
