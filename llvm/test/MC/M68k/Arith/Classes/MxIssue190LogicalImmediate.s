; RUN: llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
; RUN:   -filetype=obj %s -o %t.o
; RUN: llvm-objdump --mcpu=M68000 -d %t.o | FileCheck %s --check-prefix=DIS

; Dedicated ANDI register forms accept the full encoded immediate width.
; ENC: andi.b #255, %d0
; ENC-SAME: encoding: [0x02,0x00,0x00,0xff]
andib #255,d0
; ENC: andi.w #57344, %d1
; ENC-SAME: encoding: [0x02,0x41,0xe0,0x00]
andiw #0xe000,d1
; ENC: andi.l #305419896, %d2
; ENC-SAME: encoding: [0x02,0x82,0x12,0x34,0x56,0x78]
andil #0x12345678,d2

; The signed minimum and unsigned maximum values are both valid at each width.
; ENC: andi.b #-128, %d3
; ENC-SAME: encoding: [0x02,0x03,0x00,0x80]
andib #-128,d3
; ENC: andi.w #65535, %d4
; ENC-SAME: encoding: [0x02,0x44,0xff,0xff]
andiw #65535,d4
; ENC: andi.l #-2147483648, %d5
; ENC-SAME: encoding: [0x02,0x85,0x80,0x00,0x00,0x00]
andil #-2147483648,d5
; ENC: andi.w #-32768, %d6
; ENC-SAME: encoding: [0x02,0x46,0x80,0x00]
andiw #-32768,d6
; ENC: andi.l #4294967295, %d7
; ENC-SAME: encoding: [0x02,0x87,0xff,0xff,0xff,0xff]
andil #4294967295,d7

; Immediate logical operations accept indirect and displaced destinations.
; The immediate extension precedes any effective-address displacement.
; ENC: ori.b #1, (%a0)
; ENC-SAME: encoding: [0x00,0x10,0x00,0x01]
orib #1,a0@
; ENC: ori.w #4660, (4,%a1)
; ENC-SAME: encoding: [0x00,0x69,0x12,0x34,0x00,0x04]
oriw #0x1234,4(a1)
; ENC: ori.l #305419896, (%a2)
; ENC-SAME: encoding: [0x00,0x92,0x12,0x34,0x56,0x78]
oril #0x12345678,a2@

; ENC: andi.b #128, (4,%a0)
; ENC-SAME: encoding: [0x02,0x28,0x00,0x80,0x00,0x04]
andib #0x80,4(a0)
; ENC: andi.w #57344, (%a1)
; ENC-SAME: encoding: [0x02,0x51,0xe0,0x00]
andiw #0xe000,a1@
; ENC: andi.l #305419896, (4,%a2)
; ENC-SAME: encoding: [0x02,0xaa,0x12,0x34,0x56,0x78,0x00,0x04]
andil #0x12345678,4(a2)

; Object disassembly decodes the new immediate-to-memory encodings.
; DIS: andi.b #255, %d0
; DIS: andi.w #57344, %d1
; DIS: andi.l #305419896, %d2
; DIS: andi.b #128, %d3
; DIS: andi.w #65535, %d4
; DIS: andi.l #2147483648, %d5
; DIS: or.b #1, (%a0)
; DIS: or.w #4660, (4,%a1)
; DIS: or.l #305419896, (%a2)
; DIS: and.b #128, (4,%a0)
; DIS: and.w #57344, (%a1)
; DIS: and.l #305419896, (4,%a2)
