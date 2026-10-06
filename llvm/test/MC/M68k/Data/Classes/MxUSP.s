; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t
; RUN: llvm-objdump --mcpu=M68000 -d %t | FileCheck %s --check-prefix=DIS

; MOVE USP is part of the original M68000 family and transfers a distinct
; user stack pointer to and from an address register.
; ENC: move.l %usp, %a0
; ENC-SAME: encoding: [0x4e,0x68]
move.l %usp, %a0
; ENC: move.l %a0, %usp
; ENC-SAME: encoding: [0x4e,0x60]
move.l %a0, %usp

; DIS: move.l %usp, %a0
; DIS: move.l %a0, %usp
