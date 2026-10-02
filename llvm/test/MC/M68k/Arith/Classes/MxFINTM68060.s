; RUN: llvm-mc -triple=m68k -mcpu=M68060 -show-encoding < %s | FileCheck %s

; FINT is a native MC68060 operation, although it requires emulation on the
; MC68040. Its rounding behavior still follows the FPCR.
; CHECK: fint.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x01]
fintx %fp1, %fp0
