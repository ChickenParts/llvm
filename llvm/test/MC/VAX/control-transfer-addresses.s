# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o

# GNU as 2.45 encodes an unprefixed absolute JSB/JMP/call address with the
# absolute mode (0x9f). A `$` operand remains an immediate; registers,
# displacements, and symbols keep their existing operand forms.

jsb 0x2004884f
# CHECK: jsb 537167951{{.*}}encoding: [0x16,0x9f,0x4f,0x88,0x04,0x20]
jmp 0x2004884f
# CHECK: jmp 537167951{{.*}}encoding: [0x17,0x9f,0x4f,0x88,0x04,0x20]

jsb 18
# CHECK: jsb 18{{.*}}encoding: [0x16,0x9f,0x12,0x00,0x00,0x00]
jmp 18
# CHECK: jmp 18{{.*}}encoding: [0x17,0x9f,0x12,0x00,0x00,0x00]

jsb $18
# CHECK: jsb $18{{.*}}encoding: [0x16,0x12]
jmp $18
# CHECK: jmp $18{{.*}}encoding: [0x17,0x12]

jsb %r2
# CHECK: jsb %r2{{.*}}encoding: [0x16,0x52]
jmp 4(%r1)
# CHECK: jmp 4(%r1){{.*}}encoding: [0x17,0xa1,0x04]

jsb target
# CHECK: jsb target{{.*}}encoding: [0x16,0xef,A,A,A,A]
# CHECK: kind: FIXUP_VAX_PC32
jmp target
# CHECK: jmp target{{.*}}encoding: [0x17,0xef,A,A,A,A]
# CHECK: kind: FIXUP_VAX_PC32
target: nop

# Keep CALLS's immediate argument count and CALLG's deferred argument-list
# operand intact when their procedure address is absolute.
calls $2, 0x2004884f
# CHECK: calls $2, 537167951{{.*}}encoding: [0xfb,0x02,0x9f,0x4f,0x88,0x04,0x20]
callg (%sp), 0x2004884f
# CHECK: callg (%sp), 537167951{{.*}}encoding: [0xfa,0x6e,0x9f,0x4f,0x88,0x04,0x20]
