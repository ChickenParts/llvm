; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s | llvm-objdump -d --mcpu=M68040 - | FileCheck %s --check-prefix=DIS

; Motorola syntax orders the result pair as Dr:Dq. Size bit 0 consumes the
; 32-bit dividend from Dq; size bit 1 consumes the 64-bit Dr:Dq dividend.
; ENC: divsl.l %d3, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x43,0x18,0x00]
divsl.l %d3, %d0:%d1
; ENC: divsl.l %d3, %d1:%d0
; ENC-SAME: encoding: [0x4c,0x43,0x08,0x01]
divsl.l %d3, %d1:%d0
; ENC: divs.l %d3, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x43,0x1c,0x00]
divs.l %d3, %d0:%d1
; ENC: divul.l %d3, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x43,0x10,0x00]
divul.l %d3, %d0:%d1
; ENC: divu.l %d3, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x43,0x14,0x00]
divu.l %d3, %d0:%d1

; The bounded pair source subset includes immediate and memory sources.
; Absolute short/long are omitted because this parser cannot distinguish them
; and would truncate a long address. PC-relative modes are architecturally
; legal but are not modeled by these pair records.
; ENC: divsl.l #305419896, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7c,0x18,0x00,0x12,0x34,0x56,0x78]
divsl.l #0x12345678, %d0:%d1
; ENC: divsl.l (%a0), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x50,0x18,0x00]
divsl.l (%a0), %d0:%d1
; ENC: divsl.l (%a1)+, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x59,0x18,0x00]
divsl.l (%a1)+, %d0:%d1
; ENC: divsl.l -(%a2), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x62,0x18,0x00]
divsl.l -(%a2), %d0:%d1
; ENC: divsl.l (8,%sp), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x6f,0x18,0x00,0x00,0x08]
divsl.l 8(%sp), %d0:%d1
; ENC: divsl.l (4,%a0,%d2.W), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x70,0x18,0x00,0x20,0x04]
divsl.l (4,%a0,%d2.w), %d0:%d1
; ENC: divs.l #3, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7c,0x1c,0x00,0x00,0x00,0x00,0x03]
divs.l #3, %d0:%d1
; ENC: divul.l #3, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7c,0x10,0x00,0x00,0x00,0x00,0x03]
divul.l #3, %d0:%d1
; ENC: divu.l #3, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7c,0x14,0x00,0x00,0x00,0x00,0x03]
divu.l #3, %d0:%d1

; DIS: divsl.l %d3, %d0:%d1
; DIS: divsl.l %d3, %d1:%d0
; DIS: divs.l %d3, %d0:%d1
; DIS: divul.l %d3, %d0:%d1
; DIS: divu.l %d3, %d0:%d1
; DIS: divsl.l #305419896, %d0:%d1
; DIS: divsl.l (%a0), %d0:%d1
; DIS: divsl.l (%a1)+, %d0:%d1
; DIS: divsl.l -(%a2), %d0:%d1
; DIS: divsl.l (8,%sp), %d0:%d1
; DIS: divsl.l (4,%a0,%d2.W), %d0:%d1
; DIS: divs.l #3, %d0:%d1
; DIS: divul.l #3, %d0:%d1
; DIS: divu.l #3, %d0:%d1
