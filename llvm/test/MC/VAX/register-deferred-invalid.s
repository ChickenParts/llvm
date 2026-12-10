# REQUIRES: vax-registered-target
# RUN: not llvm-mc -triple=vax-unknown-elf %s 2>&1 | FileCheck %s
movl (%psl), %r0
# CHECK: error: expected base register in register-indirect operand
movl (%r4, %r0
# CHECK: error: expected ')' after base register
movl %r4[%r0], %r1
# CHECK: error: indexed operand requires a memory base
movl %psl, %r0
# CHECK: error: invalid operand for instruction
tstl %psl
# CHECK: error: invalid operand for instruction
movb 64, %r0
# CHECK: error: invalid operand for instruction
