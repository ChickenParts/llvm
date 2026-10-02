; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding < %s | FileCheck %s

; Typed scalar transfers between memory and an FPU data register.
; CHECK: fmove.s (%a0), %fp0
; CHECK-SAME: encoding: [0xf2,0x10,0x44,0x00]
fmove.s (%a0), %fp0

; CHECK: fmove.d (%a0), %fp0
; CHECK-SAME: encoding: [0xf2,0x10,0x54,0x00]
fmove.d (%a0), %fp0

; CHECK: fmove.s %fp0, (%a0)
; CHECK-SAME: encoding: [0xf2,0x10,0x64,0x00]
fmove.s %fp0, (%a0)

; CHECK: fmove.d %fp0, (%a0)
; CHECK-SAME: encoding: [0xf2,0x10,0x74,0x00]
fmove.d %fp0, (%a0)

; Full extended transfers are used to preserve all 80 register bits across
; calls.  The M68k memory format occupies 12 bytes.
; CHECK: fmove.x (4,%a0), %fp2
; CHECK-SAME: encoding: [0xf2,0x28,0x49,0x00,0x00,0x04]
fmove.x 4(%a0), %fp2

; CHECK: fmove.x %fp2, (4,%a0)
; CHECK-SAME: encoding: [0xf2,0x28,0x69,0x00,0x00,0x04]
fmove.x %fp2, 4(%a0)
