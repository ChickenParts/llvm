# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d %t.o | FileCheck %s --check-prefix=DISASM

# Instruction bytes independently checked against GNU as 2.45.

movl %r1,%r2
# DISASM: movl %r1, %r2
# CHECK: encoding: [0xd0,0x51,0x52]

movb %r1,%r2
# DISASM: movb %r1, %r2
# CHECK: encoding: [0x90,0x51,0x52]

movw %r1,%r2
# DISASM: movw %r1, %r2
# CHECK: encoding: [0xb0,0x51,0x52]

movzbl %r1,%r2
# DISASM: movzbl %r1, %r2
# CHECK: encoding: [0x9a,0x51,0x52]

movzwl %r1,%r2
# DISASM: movzwl %r1, %r2
# CHECK: encoding: [0x3c,0x51,0x52]

cvtbl %r1,%r2
# DISASM: cvtbl %r1, %r2
# CHECK: encoding: [0x98,0x51,0x52]

cvtwl %r1,%r2
# DISASM: cvtwl %r1, %r2
# CHECK: encoding: [0x32,0x51,0x52]

mnegl %r1,%r2
# DISASM: mnegl %r1, %r2
# CHECK: encoding: [0xce,0x51,0x52]

mcoml %r1,%r2
# DISASM: mcoml %r1, %r2
# CHECK: encoding: [0xd2,0x51,0x52]

addl2 %r1,%r2
# DISASM: addl2 %r1, %r2
# CHECK: encoding: [0xc0,0x51,0x52]

subl2 %r1,%r2
# DISASM: subl2 %r1, %r2
# CHECK: encoding: [0xc2,0x51,0x52]

mull2 $7,%r2
# DISASM: mull2 $7, %r2
# CHECK: encoding: [0xc4,0x07,0x52]

cmpl %r1,%r2
# DISASM: cmpl %r1, %r2
# CHECK: encoding: [0xd1,0x51,0x52]

adwc %r1,%r2
# DISASM: adwc %r1, %r2
# CHECK: encoding: [0xd8,0x51,0x52]

mtpr %r1,%r2
# DISASM: mtpr %r1, %r2
# CHECK: encoding: [0xda,0x51,0x52]

mfpr %r1,%r2
# DISASM: mfpr %r1, %r2
# CHECK: encoding: [0xdb,0x51,0x52]

movab 4(%r1),%r2
# DISASM: movab 4(%r1), %r2
# CHECK: encoding: [0x9e,0xa1,0x04,0x52]

addl3 %r1,%r2,%r3
# DISASM: addl3 %r1, %r2, %r3
# CHECK: encoding: [0xc1,0x51,0x52,0x53]

subl3 %r1,%r2,%r3
# DISASM: subl3 %r1, %r2, %r3
# CHECK: encoding: [0xc3,0x51,0x52,0x53]

mull3 %r1,%r2,%r3
# DISASM: mull3 %r1, %r2, %r3
# CHECK: encoding: [0xc5,0x51,0x52,0x53]

divl3 %r1,%r2,%r3
# DISASM: divl3 %r1, %r2, %r3
# CHECK: encoding: [0xc7,0x51,0x52,0x53]

bisl3 %r1,%r2,%r3
# DISASM: bisl3 %r1, %r2, %r3
# CHECK: encoding: [0xc9,0x51,0x52,0x53]

bicl3 %r1,%r2,%r3
# DISASM: bicl3 %r1, %r2, %r3
# CHECK: encoding: [0xcb,0x51,0x52,0x53]

xorl3 %r1,%r2,%r3
# DISASM: xorl3 %r1, %r2, %r3
# CHECK: encoding: [0xcd,0x51,0x52,0x53]

subb3 %r1,%r2,%r3
# DISASM: subb3 %r1, %r2, %r3
# CHECK: encoding: [0x83,0x51,0x52,0x53]

tstl %r3
# DISASM: tstl %r3
# CHECK: encoding: [0xd5,0x53]

clrl %r3
# DISASM: clrl %r3
# CHECK: encoding: [0xd4,0x53]

incl %r3
# DISASM: incl %r3
# CHECK: encoding: [0xd6,0x53]

decl %r3
# DISASM: decl %r3
# CHECK: encoding: [0xd7,0x53]

pushl %r3
# DISASM: pushl %r3
# CHECK: encoding: [0xdd,0x53]

pushab 4(%r3)
# DISASM: pushab 4(%r3)
# CHECK: encoding: [0x9f,0xa3,0x04]

ashl %r1,%r2,%r3
# DISASM: ashl %r1, %r2, %r3
# CHECK: encoding: [0x78,0x51,0x52,0x53]

movq %r2,%r4
# DISASM: movq %r2, %r4
# CHECK: encoding: [0x7d,0x52,0x54]

mnegb %r1,%r2
# DISASM: mnegb %r1, %r2
# CHECK: encoding: [0x8e,0x51,0x52]
