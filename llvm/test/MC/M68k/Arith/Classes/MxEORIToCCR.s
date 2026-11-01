# RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

# NXP M68000 Family PRM 4-104: EORI to CCR is a byte operation. Its
# immediate occupies the low byte of the following word.
# CHECK: eori.b #16, %ccr
# CHECK-SAME: encoding: [0x0a,0x3c,0x00,0x10]
eori.b #16, %ccr
