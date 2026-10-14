; RUN: llvm-mc -triple=m68k -mcpu=M68020 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s

; GAS accepted EORB with an immediate as EORI, including the CCR form.
; CHECK: eori.b #16, %ccr
; CHECK-SAME: encoding: [0x0a,0x3c,0x00,0x10]
eorb #16,cc
