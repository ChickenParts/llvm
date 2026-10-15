; RUN: llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional -show-encoding %s | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -m68k-register-prefix-optional -show-encoding %s | FileCheck %s

; Motorola M68000 Family PRM tables 3-4 and 8-5 give ORI its own 0000 opcode
; family. Keep it distinct from the generic OR effective-address encoding.
; CHECK: ori.b #1, %d0
; CHECK-SAME: encoding: [0x00,0x00,0x00,0x01]
ori.b #1, %d0
; CHECK: ori.w #2, %d1
; CHECK-SAME: encoding: [0x00,0x41,0x00,0x02]
ori.w #2, %d1
; CHECK: ori.l #3, %d2
; CHECK-SAME: encoding: [0x00,0x82,0x00,0x00,0x00,0x03]
ori.l #3, %d2

; Fused Sun mnemonics select the corresponding architectural ORI opcode.
; CHECK: ori.b #4, %d3
; CHECK-SAME: encoding: [0x00,0x03,0x00,0x04]
orib #4, d3
; CHECK: ori.w #5, %d4
; CHECK-SAME: encoding: [0x00,0x44,0x00,0x05]
oriw #5, d4
; CHECK: ori.l #6, %d5
; CHECK-SAME: encoding: [0x00,0x85,0x00,0x00,0x00,0x06]
oril #6, d5

; The generic OR immediate-source form retains its distinct opcode.
; CHECK: or.l #1, %d0
; CHECK-SAME: encoding: [0x80,0xbc,0x00,0x00,0x00,0x01]
or.l #1, %d0

; Existing privileged-register handling stays on its special encoding.
; CHECK: ori.w #1792, %sr
; CHECK-SAME: encoding: [0x00,0x7c,0x07,0x00]
ori.w #1792, %sr

; Immediate EOR selects EORI, while preserving the existing CCR special form.
; CHECK: eori.b #7, %d0
; CHECK-SAME: encoding: [0x0a,0x00,0x00,0x07]
eor.b #7, %d0
; CHECK: eori.w #8, %d1
; CHECK-SAME: encoding: [0x0a,0x41,0x00,0x08]
eor.w #8, %d1
; CHECK: eori.l #9, %d2
; CHECK-SAME: encoding: [0x0a,0x82,0x00,0x00,0x00,0x09]
eor.l #9, %d2

; Fused Sun EOR spellings use EORI for immediate source operands.
; CHECK: eori.b #10, %d3
; CHECK-SAME: encoding: [0x0a,0x03,0x00,0x0a]
eorb #10, d3
; CHECK: eori.w #11, %d4
; CHECK-SAME: encoding: [0x0a,0x44,0x00,0x0b]
eorw #11, d4
; CHECK: eori.l #12, %d5
; CHECK-SAME: encoding: [0x0a,0x85,0x00,0x00,0x00,0x0c]
eorl #12, d5

; Register-source EOR remains EOR rather than being remapped to EORI.
; CHECK: eor.l %d0, %d1
; CHECK-SAME: encoding: [0xb1,0x81]
eor.l %d0, %d1

; CHECK: eori.b #16, %ccr
; CHECK-SAME: encoding: [0x0a,0x3c,0x00,0x10]
eorb #16, ccr
