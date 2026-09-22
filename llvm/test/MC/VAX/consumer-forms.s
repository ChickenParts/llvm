# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o

# These are the operand forms used by the isolated Rooster VAX consumer.
# Encodings are independently checked against GNU VAX binutils 2.45.

.word 0, 0x1234, -1
# CHECK: .short 0
# CHECK-NEXT: .short 4660
# CHECK-NEXT: .short -1

movl (%sp)+, %r11
# CHECK: movl (%sp)+, %r11{{.*}}encoding: [0xd0,0x8e,0x5b]
movl (%r0)+, %r1
# CHECK: movl (%r0)+, %r1{{.*}}encoding: [0xd0,0x80,0x51]

clrb (%r0)
# CHECK: clrb (%r0){{.*}}encoding: [0x94,0x60]
clrb 20(%sp)
# CHECK: clrb 20(%sp){{.*}}encoding: [0x94,0xae,0x14]
clrb (%r0)+
# CHECK: clrb (%r0)+{{.*}}encoding: [0x94,0x80]
clrb 3(%r2)
# CHECK: clrb 3(%r2){{.*}}encoding: [0x94,0xa2,0x03]

0: nop
sobgtr %r2, 0b
# CHECK: sobgtr %r2, {{.*}}encoding: [0xf5,0x52,A]
# CHECK: kind: FIXUP_VAX_PC8

.set STAGE1_STACK_TOP, 0x100000
movl $STAGE1_STACK_TOP, %sp
# CHECK: movl $1048576, %sp{{.*}}encoding: [0xd0,0x8f,0x00,0x00,0x10,0x00,0x5e]
movl $6, 0(%sp)
# CHECK: movl $6, 0(%sp){{.*}}encoding: [0xd0,0x06,0xae,0x00]
movl $255, 4(%sp)
# CHECK: movl $255, 4(%sp){{.*}}encoding: [0xd0,0x8f,0xff,0x00,0x00,0x00,0xae,0x04]

clrl 20(%sp)
# CHECK: clrl 20(%sp){{.*}}encoding: [0xd4,0xae,0x14]
clrl -4(%r1)
# CHECK: clrl -4(%r1){{.*}}encoding: [0xd4,0xa1,0xfc]
tstl 0x11C8
# CHECK: tstl 4552{{.*}}encoding: [0xd5,0x9f,0xc8,0x11,0x00,0x00]

callg (%sp), *qio_entry
qio_entry: .long 0
# CHECK: callg (%sp), *qio_entry{{.*}}encoding: [0xfa,0x6e,0xff,A,A,A,A]
