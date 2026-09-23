# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=RELOC

# Additional MC forms from the Rooster consumer.  Encodings and symbolic
# relocation behavior are compared independently with GNU VAX binutils.

movl %r12, %r0
# ENC: movl %ap, %r0{{.*}}encoding: [0xd0,0x5c,0x50]

subl2 $28, %sp
# ENC: subl2 $28, %sp{{.*}}encoding: [0xc2,0x1c,0x5e]

addl2 $28, %sp
# ENC: addl2 $28, %sp{{.*}}encoding: [0xc0,0x1c,0x5e]

mnegl $1, %r0
# ENC: mnegl $1, %r0{{.*}}encoding: [0xce,0x01,0x50]

.equ RPB_UNIT, 100
movb $42, RPB_UNIT+2(%r2)
# ENC: movb $42, 102(%r2){{.*}}encoding: [0x90,0x2a,0xa2,0x66]

cmpl %r11, $0
# ENC: cmpl %r11, $0{{.*}}encoding: [0xd1,0x5b,0x00]

ashl $9, %r4, %r8
# ENC: ashl $9, %r4, %r8{{.*}}encoding: [0x78,0x09,0x54,0x58]

ashl $-1, %r4, %r8
# ENC: ashl $-1, %r4, %r8{{.*}}encoding: [0x78,0x8f,0xff,0x54,0x58]

ashl $64, %r4, %r8
# ENC: ashl $64, %r4, %r8{{.*}}encoding: [0x78,0x8f,0x40,0x54,0x58]

ashl $external_count, %r4, %r8
# ENC: ashl $external_count, %r4, %r8{{.*}}encoding: [0x78,0x8f,A,0x54,0x58]
# ENC-NEXT: # fixup A - offset: 2, value: external_count, kind: FIXUP_VAX_8

movw $external_word, %r2
# ENC: movw $external_word, %r2{{.*}}encoding: [0xb0,0x8f,A,A,0x52]
# ENC-NEXT: # fixup A - offset: 2, value: external_word, kind: FIXUP_VAX_16

movl $external_value, %r0
# ENC: movl $external_value, %r0{{.*}}encoding: [0xd0,0x8f,A,A,A,A,0x50]
# ENC-NEXT: # fixup A - offset: 2, value: external_value, kind: FIXUP_VAX_32
movl $external_value+4, %r1
# ENC: movl $external_value+4, %r1{{.*}}encoding: [0xd0,0x8f,A,A,A,A,0x51]
# ENC-NEXT: # fixup A - offset: 2, value: external_value+4, kind: FIXUP_VAX_32

# Symbolic immediates retain width-specific absolute relocations and addends.
# RELOC: R_VAX_8 external_count 0x0
# RELOC: R_VAX_16 external_word 0x0
# RELOC: R_VAX_32 external_value 0x0
# RELOC: R_VAX_32 external_value 0x4
