# RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s

.text
.globl external_absolute

# Growing the selector preflight must preserve a long parenthesized expression
# and its relocation addend.
# CHECK: bfffo
# CHECK-SAME: encoding: [0xed,0xf9,0x00,0x06,A,A,A,A]
# CHECK-NEXT: fixup A - offset: 4, value: external_absolute+4, kind: FK_Data_4
bfffo external_absolute+(4+0+0+0+0+0+0+0+0+0+0+0+0+0+0+0+0+0+0):l{#0:#6}, %d0

# Absolute-long BFFFO accepts offset 31 and width 32 (encoded as zero).
# CHECK: bfffo $1:l{31:32}, %d7
# CHECK-SAME: encoding: [0xed,0xf9,0x77,0xc0,0x00,0x00,0x00,0x01]
bfffo 1:l{#31:#32}, %d7
