; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -filetype=obj -o %t.o < %s

declare float @llvm.copysign.f32(float, float)
declare double @llvm.copysign.f64(double, double)

define float @copy_float(float %magnitude, float %sign) {
  %r = call float @llvm.copysign.f32(float %magnitude, float %sign)
  ret float %r
}

define double @copy_double(double %magnitude, double %sign) {
  %r = call double @llvm.copysign.f64(double %magnitude, double %sign)
  ret double %r
}
