; RUN: llc -mtriple=vax-unknown-none-elf -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-chickenos -verify-machineinstrs < %s | FileCheck %s

declare double @llvm.fabs.f64(double)
declare float @llvm.copysign.f32(float, float)
declare double @llvm.sqrt.f64(double)
declare float @llvm.fma.f32(float, float, float)

define float @binary32(float %a, float %b) {
; CHECK-LABEL: binary32:
; CHECK: calls $2, __addsf3
; CHECK: calls $2, __subsf3
; CHECK: calls $2, __mulsf3
; CHECK: calls $2, __divsf3
  %add = fadd float %a, %b
  %sub = fsub float %add, %a
  %mul = fmul float %sub, %b
  %div = fdiv float %mul, %a
  ret float %div
}

define double @binary64(double %a, double %b) {
; CHECK-LABEL: binary64:
; CHECK: calls $4, __adddf3
; CHECK: calls $4, __subdf3
; CHECK: calls $4, __muldf3
; CHECK: calls $4, __divdf3
  %add = fadd double %a, %b
  %sub = fsub double %add, %a
  %mul = fmul double %sub, %b
  %div = fdiv double %mul, %a
  ret double %div
}

define i1 @ordered(float %x, float %y) {
; CHECK-LABEL: ordered:
; CHECK: calls $2, __ltsf2
  %r = fcmp olt float %x, %y
  ret i1 %r
}

define i1 @unordered(double %x, double %y) {
; CHECK-LABEL: unordered:
; CHECK: calls $4, __unorddf2
  %r = fcmp uno double %x, %y
  ret i1 %r
}

define i64 @float_to_uint64(float %x) {
; CHECK-LABEL: float_to_uint64:
; CHECK: calls $1, __fixunssfdi
  %r = fptoui float %x to i64
  ret i64 %r
}

define double @int64_to_double(i64 %x) {
; CHECK-LABEL: int64_to_double:
; CHECK: calls $2, __floatdidf
  %r = sitofp i64 %x to double
  ret double %r
}

define float @narrow(double %x) {
; CHECK-LABEL: narrow:
; CHECK: calls $2, __truncdfsf2
  %r = fptrunc double %x to float
  ret float %r
}

define double @widen(float %x) {
; CHECK-LABEL: widen:
; CHECK: calls $1, __extendsfdf2
  %r = fpext float %x to double
  ret double %r
}

define float @copy_sign(float %x, float %sign) {
; CHECK-LABEL: copy_sign:
; CHECK-NOT: calls
; CHECK: ret
  %r = call float @llvm.copysign.f32(float %x, float %sign)
  ret float %r
}

define double @neg_abs(double %x) {
; CHECK-LABEL: neg_abs:
; CHECK-NOT: calls
; CHECK: ret
  %neg = fneg double %x
  %r = call double @llvm.fabs.f64(double %neg)
  ret double %r
}

define double @libm_sqrt(double %x) {
; CHECK-LABEL: libm_sqrt:
; CHECK: calls $2, sqrt
  %r = call double @llvm.sqrt.f64(double %x)
  ret double %r
}

define float @libm_fma(float %a, float %b, float %c) {
; CHECK-LABEL: libm_fma:
; CHECK: calls $3, fmaf
  %r = call float @llvm.fma.f32(float %a, float %b, float %c)
  ret float %r
}
