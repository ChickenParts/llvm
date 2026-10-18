; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o - | llvm-objdump -d --mcpu=M68000 - | FileCheck %s --check-prefix=DIS
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t.o
; RUN: llvm-objdump -d --no-show-raw-insn %t.o \
; RUN:   | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' \
; RUN:   | llvm-mc -triple=m68k -mcpu=M68000 -motorola-integers \
; RUN:       -show-encoding | FileCheck %s --check-prefix=ROUNDTRIP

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
; Unqualified absolute constants use short form only when signed 16-bit.
; ENC: tas $ffffffffffff8000:w
; ENC-SAME: encoding: [0x4a,0xf8,0x80,0x00]
tas -32768
; ENC: tas $7fff:w
; ENC-SAME: encoding: [0x4a,0xf8,0x7f,0xff]
tas 32767
; ENC: tas $8000:l
; ENC-SAME: encoding: [0x4a,0xf9,0x00,0x00,0x80,0x00]
tas 32768
; A full unsigned 32-bit constant also defaults to absolute-long.
; ENC: tas $ffffffff:l
; ENC-SAME: encoding: [0x4a,0xf9,0xff,0xff,0xff,0xff]
tas 0xffffffff
; Explicit :w accepts the signed lower bound and unsigned upper bound.
; ENC: tas $ffffffffffff8000:w
; ENC-SAME: encoding: [0x4a,0xf8,0x80,0x00]
tas -32768:w
; ENC: tas $ffff:w
; ENC-SAME: encoding: [0x4a,0xf8,0xff,0xff]
tas 65535:w
; Explicit :l remains long for small constants and accepts the signed lower
; and unsigned upper 32-bit bounds.
; ENC: tas $5:l
; ENC-SAME: encoding: [0x4a,0xf9,0x00,0x00,0x00,0x05]
tas 5:l
; ENC: tas $ffffffff80000000:l
; ENC-SAME: encoding: [0x4a,0xf9,0x80,0x00,0x00,0x00]
tas -2147483648:l
; ENC: tas $ffffffff:l
; ENC-SAME: encoding: [0x4a,0xf9,0xff,0xff,0xff,0xff]
tas 0xffffffff:l

; DIS: tas %d0
; DIS: tas (%a0)
; DIS: tas (0,%a0)
; DIS: tas (%a1)+
; DIS: tas -(%a2)
; DIS: tas (42,%a5)
; DIS: tas (4,%a4,%d2)
; DIS: tas $1234:w
; DIS: tas $12345678
; DIS: tas $8000:w
; DIS: tas $7fff:w
; DIS: tas $8000:l
; DIS: tas $ffffffff:l
; DIS: tas $ffff:w
; DIS: tas $5:l
; DIS: tas $80000000:l
; DIS: tas $ffffffff:l
; ROUNDTRIP: tas %d0
; ROUNDTRIP-SAME: encoding: [0x4a,0xc0]
; ROUNDTRIP: tas (%a0)
; ROUNDTRIP-SAME: encoding: [0x4a,0xd0]
; ROUNDTRIP: tas (0,%a0)
; ROUNDTRIP-SAME: encoding: [0x4a,0xe8,0x00,0x00]
; ROUNDTRIP: tas (%a1)+
; ROUNDTRIP-SAME: encoding: [0x4a,0xd9]
; ROUNDTRIP: tas -(%a2)
; ROUNDTRIP-SAME: encoding: [0x4a,0xe2]
; ROUNDTRIP: tas (42,%a5)
; ROUNDTRIP-SAME: encoding: [0x4a,0xed,0x00,0x2a]
; ROUNDTRIP: tas (4,%a4,%d2)
; ROUNDTRIP-SAME: encoding: [0x4a,0xf4,0x28,0x04]
; ROUNDTRIP: tas $1234:w
; ROUNDTRIP-SAME: encoding: [0x4a,0xf8,0x12,0x34]
; ROUNDTRIP: tas $12345678:l
; ROUNDTRIP-SAME: encoding: [0x4a,0xf9,0x12,0x34,0x56,0x78]
; ROUNDTRIP: tas $8000:w
; ROUNDTRIP-SAME: encoding: [0x4a,0xf8,0x80,0x00]
; ROUNDTRIP: tas $7fff:w
; ROUNDTRIP-SAME: encoding: [0x4a,0xf8,0x7f,0xff]
; ROUNDTRIP: tas $8000:l
; ROUNDTRIP-SAME: encoding: [0x4a,0xf9,0x00,0x00,0x80,0x00]
; ROUNDTRIP: tas $ffffffff:l
; ROUNDTRIP-SAME: encoding: [0x4a,0xf9,0xff,0xff,0xff,0xff]
; ROUNDTRIP: tas $ffff:w
; ROUNDTRIP-SAME: encoding: [0x4a,0xf8,0xff,0xff]
; ROUNDTRIP: tas $5:l
; ROUNDTRIP-SAME: encoding: [0x4a,0xf9,0x00,0x00,0x00,0x05]
; ROUNDTRIP: tas $80000000:l
; ROUNDTRIP-SAME: encoding: [0x4a,0xf9,0x80,0x00,0x00,0x00]
; ROUNDTRIP: tas $ffffffff:l
; ROUNDTRIP-SAME: encoding: [0x4a,0xf9,0xff,0xff,0xff,0xff]
