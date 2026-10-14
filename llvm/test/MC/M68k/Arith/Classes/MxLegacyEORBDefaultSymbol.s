# RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s

# In canonical syntax with the optional-register dialect off, bare `cc`
# remains a symbol operand.
# CHECK: jmp cc
# CHECK-SAME: encoding: [0x4e,0xf9,A,A,A,A]
cc:
jmp cc
