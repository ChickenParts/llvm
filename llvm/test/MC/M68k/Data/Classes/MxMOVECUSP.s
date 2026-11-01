# RUN: llvm-mc -triple=m68k -mcpu=M68010 -m68k-register-prefix-optional \
# RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k -mcpu=M68010 -m68k-register-prefix-optional \
# RUN:   -filetype=obj %s -o %t
# RUN: llvm-objdump --mcpu=M68010 -d %t | FileCheck %s --check-prefix=DIS
# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU

# M68000 Family PRM: MOVEC supports USP as control register 0x800 from M68010.
# The general-register class/number remains in extension bits 15:12.
# ENC: movec %usp, %d0
# ENC-SAME: encoding: [0x4e,0x7a,0x08,0x00]
movc usp,d0
# ENC: movec %usp, %a0
# ENC-SAME: encoding: [0x4e,0x7a,0x88,0x00]
movc usp,a0
# ENC: movec %d0, %usp
# ENC-SAME: encoding: [0x4e,0x7b,0x08,0x00]
movc d0,usp
# ENC: movec %a0, %usp
# ENC-SAME: encoding: [0x4e,0x7b,0x88,0x00]
movc a0,usp

# DIS: movec %usp, %d0
# DIS: movec %usp, %a0
# DIS: movec %d0, %usp
# DIS: movec %a0, %usp

# MOVEC was introduced with M68010.
# CPU-COUNT-4: instruction requires a CPU feature not currently enabled
