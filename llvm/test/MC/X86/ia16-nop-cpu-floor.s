# RUN: llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj %s -o %t.8086.o
# RUN: llvm-objdump -s -j .text %t.8086.o | FileCheck %s --check-prefix=PRE386
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj %s -o %t.286.o
# RUN: llvm-objdump -s -j .text %t.286.o | FileCheck %s --check-prefix=PRE386
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=i386 -filetype=obj %s -o %t.386.o
# RUN: llvm-objdump -s -j .text %t.386.o | FileCheck %s --check-prefix=I386

# Two-byte padding may use an operand-size prefix only on a 386 or newer CPU.
# Check both a two-byte gap and the two-byte tail of a longer alignment gap.
.text
.code16
.space 14, 0x90
.p2align 4
.space 2, 0x90
.p2align 4

# PRE386: 0000 90909090 90909090 90909090 90909090
# PRE386: 0010 90908db4 00008db4 00008db4 00009090
# I386: 0000 90909090 90909090 90909090 90906690
# I386: 0010 90908db4 00008db4 00008db4 00006690
