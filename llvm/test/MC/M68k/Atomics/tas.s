; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o - | llvm-objdump -d --mcpu=M68000 - | FileCheck %s --check-prefix=DIS

; TAS is a byte operation and supports data-alterable effective addresses.
; The encodings below match GNU as -m68040.
; ENC: tas %d0
; ENC-SAME: encoding: [0x4a,0xc0]
tas %d0
; ENC: tas (%a0)
; ENC-SAME: encoding: [0x4a,0xd0]
tas (%a0)
; Explicit zero displacements retain the requested 16-bit EA form in LLVM.
; GNU GAS canonicalizes this particular form back to address-indirect.
; ENC: tas (0,%a0)
; ENC-SAME: encoding: [0x4a,0xe8,0x00,0x00]
tas (0,%a0)
; ENC: tas (%a1)+
; ENC-SAME: encoding: [0x4a,0xd9]
tas (%a1)+
; ENC: tas -(%a2)
; ENC-SAME: encoding: [0x4a,0xe2]
tas -(%a2)
; ENC: tas (42,%a5)
; ENC-SAME: encoding: [0x4a,0xed,0x00,0x2a]
tas (42,%a5)
; ENC: tas (4,%a4,%d2)
; ENC-SAME: encoding: [0x4a,0xf4,0x28,0x04]
tas (4,%a4,%d2)
; ENC: tas $1234:w
; ENC-SAME: encoding: [0x4a,0xf8,0x12,0x34]
tas 0x1234:w
; ENC: tas $12345678
; ENC-SAME: encoding: [0x4a,0xf9,0x12,0x34,0x56,0x78]
tas 0x12345678:l

; DIS: tas %d0
; DIS: tas (%a0)
; DIS: tas (0,%a0)
; DIS: tas (%a1)+
; DIS: tas -(%a2)
; DIS: tas (42,%a5)
; DIS: tas (4,%a4,%d2)
; DIS: tas $1234:w
; DIS: tas $12345678
