# REQUIRES: vax-registered-target
# RUN: not llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s

pushr $65536
# CHECK: error: immediate is out of range for operand width
popr $-32769
# CHECK: error: immediate is out of range for operand width
calls $4294967296, 1000(%r4)
# CHECK: error: immediate is out of range for operand width
calls $-2147483649, 1000(%r4)
# CHECK: error: immediate is out of range for operand width
movb $256, %r0
# CHECK: error: immediate is out of range for operand width
movb $-129, %r0
# CHECK: error: immediate is out of range for operand width
movw $65536, %r0
# CHECK: error: immediate is out of range for operand width
movw $-32769, %r0
# CHECK: error: immediate is out of range for operand width
