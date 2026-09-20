# REQUIRES: vax-registered-target
# RUN: not llvm-mc -triple=vax-unknown-elf %s 2>&1 | FileCheck %s

movl 4(%bogus), %r0
# CHECK: error: expected base register in displacement operand
movl 4(%ap, %r0
# CHECK: error: expected ')' after base register
movl 2147483648(%ap), %r0
# CHECK: error: displacement must be a signed 32-bit constant
movl -2147483649(%ap), %r0
# CHECK: error: displacement must be a signed 32-bit constant
movl symbol(%ap), %r0
# CHECK: error: displacement must be a signed 32-bit constant
movl *4(%ap), %r0
# CHECK: error: deferred operands are not supported
movl 4(%ap)[%r1], %r0
# CHECK: error: indexed operands are not supported
movl 4(%psl), %r0
# CHECK: error: expected base register in displacement operand
