; RUN: llvm-mc -triple=m68k -mcpu=M68040 -mattr=+fpu-emulation -show-encoding < %s | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68030 -mattr=+isa-68882 -show-encoding < %s | FileCheck %s
; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding < %s 2>&1 | FileCheck %s --check-prefix=NO-EMULATION

; Original NeXT libm and SDK INLINE_MATH spellings.
; CHECK: fasin.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x0c]
fasinx %fp1, %fp0

; CHECK: facos.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x1c]
facosx %fp1, %fp0

; CHECK: fatan.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x0a]
fatanx %fp1, %fp0

; CHECK: fatanh.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x0d]
fatanhx %fp1, %fp0

; CHECK: fsin.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x0e]
fsinx %fp1, %fp0

; CHECK: fcos.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x1d]
fcosx %fp1, %fp0

; CHECK: ftan.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x0f]
ftanx %fp1, %fp0

; CHECK: fcosh.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x19]
fcoshx %fp1, %fp0

; CHECK: fsinh.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x02]
fsinhx %fp1, %fp0

; CHECK: ftanh.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x09]
ftanhx %fp1, %fp0

; CHECK: fetox.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x10]
fetoxx %fp1, %fp0

; CHECK: fetoxm1.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x08]
fetoxm1x %fp1, %fp0

; CHECK: flogn.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x14]
flognx %fp1, %fp0

; CHECK: flog10.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x15]
flog10x %fp1, %fp0

; CHECK: flognp1.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x06]
flognp1x %fp1, %fp0

; CHECK: fint.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x01]
fintx %fp1, %fp0

; CHECK: fgetexp.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x1e]
fgetexpx %fp1, %fp0

; CHECK: fsqrt.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x04]
fsqrtx %fp1, %fp0

; CHECK: fabs.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x18]
fabsx %fp1, %fp0

; The first FP operand is tied to the output by the original "0" constraint.
; CHECK: frem.x %fp1, %fp0
; CHECK-SAME: encoding: [0xf2,0x00,0x04,0x25]
fremx %fp1, %fp0

; CHECK: fscale.l %d2, %fp0
; CHECK-SAME: encoding: [0xf2,0x02,0x40,0x26]
fscalel %d2, %fp0

; The original SDK reads and writes FPSR with "=g"/"g" constraints. Exercise
; both direct data-register and stack-frame effective-address encodings.
; CHECK: fmove.l %fpsr, %d0
; CHECK-SAME: encoding: [0xf2,0x00,0xa8,0x00]
fmovel fps, %d0

; CHECK: fmove.l %d0, %fpsr
; CHECK-SAME: encoding: [0xf2,0x00,0x88,0x00]
fmovel %d0, fps

; CHECK: fmove.l %fpsr, (4,%a0)
; CHECK-SAME: encoding: [0xf2,0x28,0xa8,0x00,0x00,0x04]
fmovel fps, 4(%a0)

; CHECK: fmove.l (4,%a0), %fpsr
; CHECK-SAME: encoding: [0xf2,0x28,0x88,0x00,0x00,0x04]
fmovel 4(%a0), fps

; The SDK INLINE_MATH rounding helper also saves and restores FPCR through
; `fmovel fpc,%0` and `fmovel %0,fpc`, using the same general constraints.
; CHECK: fmove.l %fpcr, %d1
; CHECK-SAME: encoding: [0xf2,0x01,0xb0,0x00]
fmovel fpc, %d1

; CHECK: fmove.l %d1, %fpcr
; CHECK-SAME: encoding: [0xf2,0x01,0x90,0x00]
fmovel %d1, fpc

; CHECK: fmove.l %fpcr, (4,%a0)
; CHECK-SAME: encoding: [0xf2,0x28,0xb0,0x00,0x00,0x04]
fmovel fpc, 4(%a0)

; CHECK: fmove.l (4,%a0), %fpcr
; CHECK-SAME: encoding: [0xf2,0x28,0x90,0x00,0x00,0x04]
fmovel 4(%a0), fpc

; NO-EMULATION-COUNT-19: instruction requires a CPU feature not currently enabled
