# RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
# RUN: llvm-objdump --mcpu=M68020 -d %t | FileCheck %s --check-prefix=DIS
# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=CPU
# RUN: not llvm-mc -triple=m68k -mcpu=M68010 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=CPU

# Static Dn fields use the same extension word as the memory form. Offset is
# bits 10..6, width is bits 4..0, and the destination occupies bits 15..12.
# ENC: bfextu %d2{0:3}, %d1
# ENC-SAME: encoding: [0xe9,0xc2,0x10,0x03]
bfextu %d2{0:3}, %d1
# ENC: bfextu %d3{0:3}, %d6
# ENC-SAME: encoding: [0xe9,0xc3,0x60,0x03]
bfextu %d3{0:3}, %d6
rts

# DIS: bfextu %d2{0:3}, %d1
# DIS: bfextu %d3{0:3}, %d6
# DIS: rts
# CPU-COUNT-2: error: instruction requires a CPU feature not currently enabled
