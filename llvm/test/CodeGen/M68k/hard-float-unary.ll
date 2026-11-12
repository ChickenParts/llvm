; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=LEGACY

declare float @llvm.sqrt.f32(float)
declare double @llvm.sqrt.f64(double)

define float @square_root_float(float %x) {
; CHECK-LABEL: square_root_float:
; CHECK: fssqrt.x
; CHECK: fmove.s %fp{{[0-7]}},
; CHECK: rts
; LEGACY-LABEL: square_root_float:
; LEGACY: fsqrt.x
; LEGACY: rts
  %r = call float @llvm.sqrt.f32(float %x)
  ret float %r
}

define double @square_root_double(double %x) {
; CHECK-LABEL: square_root_double:
; CHECK: fdsqrt.x
; CHECK: fmove.d %fp{{[0-7]}},
; CHECK: rts
; LEGACY-LABEL: square_root_double:
; LEGACY: fsqrt.x
; LEGACY: rts
  %r = call double @llvm.sqrt.f64(double %x)
  ret double %r
}
