# REQUIRES: vax-registered-target
# RUN: not llvm-mc -triple=vax-unknown-elf -show-encoding %s 2>&1 | FileCheck %s

movl *-(%r1), %r2
# CHECK: error: auto-decrement cannot be deferred
movl %r1[%r3], %r2
# CHECK: error: indexed operand requires a memory base
movl (%r1)[%psl], %r2
# CHECK: error: condition code register cannot be an index
movl *%psl, %r2
# CHECK: error: condition code register has no operand specifier
movl (%r1)[%pc], %r2
# CHECK: error: program counter cannot be an index register
movl (%r1)[%r2][%r3], %r0
# CHECK: error: multiple index registers are not supported
movl $4[%r1], %r0
# CHECK: error: immediate operand cannot be indexed
movl %r1, (%pc)+
# CHECK: error: invalid operand for instruction
brb 4(%sp)
# CHECK: error: invalid operand for instruction
brw (%r1)
# CHECK: error: invalid operand for instruction
