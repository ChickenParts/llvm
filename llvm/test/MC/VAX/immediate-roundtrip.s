# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=vax-unknown-elf %s | llvm-mc -triple=vax-unknown-elf -show-encoding | FileCheck %s

# VAXOp operands must retain immediate syntax across MC parsing and printing.
pushl $immediate_symbol
# CHECK: pushl $immediate_symbol

mtpr $7, $18
# CHECK: mtpr $7, $18

mfpr $18, %r0
# CHECK: mfpr $18, %r0
