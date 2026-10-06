; RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
; RUN: llvm-objdump -d --mcpu=M68020 %t | FileCheck %s --check-prefix=DIS

; Explicit PC-relative index widths and scales survive assembly and disassembly.
; ENC: lea (0,%pc,%d0.W), %a0
; ENC-SAME: encoding: [0x41,0xfb,0x01,0x30,0x00,0x00,0x00,0x00]
lea (0,%pc,%d0.w),%a0
; ENC: lea (0,%pc,%d0.L), %a0
; ENC-SAME: encoding: [0x41,0xfb,0x09,0x30,0x00,0x00,0x00,0x00]
lea (0,%pc,%d0.l),%a0
; ENC: lea (0,%pc,%d0.W*4), %a0
; ENC-SAME: encoding: [0x41,0xfb,0x05,0x30,0x00,0x00,0x00,0x00]
lea (0,%pc,%d0.w*4),%a0
; ENC: lea (0,%pc,%d0.L*4), %a0
; ENC-SAME: encoding: [0x41,0xfb,0x0d,0x30,0x00,0x00,0x00,0x00]
lea (0,%pc,%d0.l*4),%a0

; DIS: lea (0,%pc,%d0.W), %a0
; DIS: lea (0,%pc,%d0.L), %a0
; DIS: lea (0,%pc,%d0.W*4), %a0
; DIS: lea (0,%pc,%d0.L*4), %a0
