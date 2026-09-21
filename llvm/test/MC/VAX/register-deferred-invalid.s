# REQUIRES: vax-registered-target
# RUN: not llvm-mc -triple=vax-unknown-elf %s 2>&1 | FileCheck %s
movl (%psl), %r0
# CHECK: error: expected base register in deferred operand
movl (%r4, %r0
# CHECK: error: expected ')' after base register
movl (%r4)[%r0], %r1
# CHECK: error: indexed operands are not supported
movb 64, %r0
# CHECK: error: invalid operand for instruction
movw $symbol, %r0
# CHECK: error: invalid operand for instruction
