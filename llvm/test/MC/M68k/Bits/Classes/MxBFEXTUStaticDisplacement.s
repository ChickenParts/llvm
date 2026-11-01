# RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
# RUN: llvm-objdump --mcpu=M68020 -d %t | FileCheck %s --check-prefix=DIS
# RUN: not llvm-mc -triple=m68k -mcpu=M68010 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU

# The PRM's static form uses Do=0 and Dw=0. Width 32 is encoded as zero.
# This d16(An) test checks EA mode/register, selector field order, and that
# the displacement word follows the bit-field extension word.
# ENC: bfextu 4(%a0){1:1}, %d1
# ENC-SAME: encoding: [0xe9,0xe8,0x10,0x41,0x00,0x04]
bfextu 4(%a0){1:1}, %d1

# Signed d16 and maximum static selectors remain representable.
# ENC: bfextu -32768(%a1){31:32}, %d7
# ENC-SAME: encoding: [0xe9,0xe9,0x77,0xc0,0x80,0x00]
bfextu -32768(%a1){31:32}, %d7
# ENC: bfextu 32767(%a2){0:1}, %d2
# ENC-SAME: encoding: [0xe9,0xea,0x20,0x01,0x7f,0xff]
bfextu 32767(%a2){0:1}, %d2

# Existing dynamic, non-displaced selector form remains intact.
# ENC: bfextu (%a0){%d0:%d1}, %d0
# ENC-SAME: encoding: [0xe9,0xd0,0x08,0x21]
bfextu (%a0){%d0:%d1}, %d0
rts

# DIS: bfextu 4(%a0){1:1}, %d1
# DIS: bfextu -32768(%a1){31:32}, %d7
# DIS: bfextu 32767(%a2){0:1}, %d2
# DIS: bfextu (%a0){%d0:%d1}, %d0
# DIS: rts

# CPU-COUNT-4: error: instruction requires a CPU feature not currently enabled
