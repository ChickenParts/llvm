# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d %t.o | FileCheck %s --check-prefix=DISASM

# Checked against GNU as 2.45.

movb $-128,%r3
# CHECK: encoding: [0x90,0x8f,0x80,0x53]
# DISASM: movb $-128, %r3

movb $-1,%r3
# CHECK: encoding: [0x90,0x8f,0xff,0x53]
# DISASM: movb $-1, %r3

movb $0,%r3
# CHECK: encoding: [0x90,0x00,0x53]
# DISASM: movb $0, %r3

movb $63,%r3
# CHECK: encoding: [0x90,0x3f,0x53]
# DISASM: movb $63, %r3

movb $64,%r3
# CHECK: encoding: [0x90,0x8f,0x40,0x53]
# DISASM: movb $64, %r3

movb $127,%r3
# CHECK: encoding: [0x90,0x8f,0x7f,0x53]
# DISASM: movb $127, %r3

movb $128,%r3
# CHECK: encoding: [0x90,0x8f,0x80,0x53]
# DISASM: movb $-128, %r3

movb $255,%r3
# CHECK: encoding: [0x90,0x8f,0xff,0x53]
# DISASM: movb $-1, %r3

movw $-32768,%r3
# CHECK: encoding: [0xb0,0x8f,0x00,0x80,0x53]
# DISASM: movw $-32768, %r3

movw $-1,%r3
# CHECK: encoding: [0xb0,0x8f,0xff,0xff,0x53]
# DISASM: movw $-1, %r3

movw $0,%r3
# CHECK: encoding: [0xb0,0x00,0x53]
# DISASM: movw $0, %r3

movw $63,%r3
# CHECK: encoding: [0xb0,0x3f,0x53]
# DISASM: movw $63, %r3

movw $64,%r3
# CHECK: encoding: [0xb0,0x8f,0x40,0x00,0x53]
# DISASM: movw $64, %r3

movw $32767,%r3
# CHECK: encoding: [0xb0,0x8f,0xff,0x7f,0x53]
# DISASM: movw $32767, %r3

movw $32768,%r3
# CHECK: encoding: [0xb0,0x8f,0x00,0x80,0x53]
# DISASM: movw $-32768, %r3

movw $65535,%r3
# CHECK: encoding: [0xb0,0x8f,0xff,0xff,0x53]
# DISASM: movw $-1, %r3
