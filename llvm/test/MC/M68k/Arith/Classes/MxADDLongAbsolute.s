# RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t
# RUN: llvm-objdump --mcpu=M68000 -d %t | FileCheck %s --check-prefix=DIS

# ADD.L from absolute-long memory to Dn uses opmode 010 and EA mode 111/001.
# The control keeps the already-supported address-register-indirect form.
# ENC: add.l $12345678:l, %d0
# ENC-SAME: encoding: [0xd0,0xb9,0x12,0x34,0x56,0x78]
add.l 0x12345678:l, %d0
# The signed lower boundary has the same 32-bit address pattern as 0x80000000.
# ENC: add.l
# ENC-SAME: encoding: [0xd0,0xb9,0x80,0x00,0x00,0x00]
add.l -0x80000000:l, %d0
# ENC: add.l $ffffffff:l, %d7
# ENC-SAME: encoding: [0xde,0xb9,0xff,0xff,0xff,0xff]
add.l 0xffffffff:l, %d7
# ENC: add.l (%a0), %d0
# ENC-SAME: encoding: [0xd0,0x90]
add.l (%a0), %d0
rts

# DIS: add.l $12345678:l, %d0
# DIS: add.l $80000000:l, %d0
# DIS: add.l $ffffffff:l, %d7
# DIS: add.l (%a0), %d0
# DIS: rts
