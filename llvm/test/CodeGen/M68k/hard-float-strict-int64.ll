; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
declare float @llvm.experimental.constrained.sitofp.f32.i64(i64, metadata, metadata)
declare i64 @llvm.experimental.constrained.fptosi.i64.f32(float, metadata)
define i32 @signed_to32(i64 %value) strictfp {
; CHECK-LABEL: signed_to32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatdisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %f = call float @llvm.experimental.constrained.sitofp.f32.i64(i64 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %r = bitcast float %f to i32
  ret i32 %r
}
define i64 @signed_from32(float %value) strictfp {
; CHECK-LABEL: signed_from32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixsfdi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %r = call i64 @llvm.experimental.constrained.fptosi.i64.f32(float %value, metadata !"fpexcept.strict")
  ret i64 %r
}
declare float @llvm.experimental.constrained.uitofp.f32.i64(i64, metadata, metadata)
declare i64 @llvm.experimental.constrained.fptoui.i64.f32(float, metadata)
define i32 @unsigned_to32(i64 %value) strictfp {
; CHECK-LABEL: unsigned_to32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatundisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %f = call float @llvm.experimental.constrained.uitofp.f32.i64(i64 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %r = bitcast float %f to i32
  ret i32 %r
}
define i64 @unsigned_from32(float %value) strictfp {
; CHECK-LABEL: unsigned_from32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunssfdi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %r = call i64 @llvm.experimental.constrained.fptoui.i64.f32(float %value, metadata !"fpexcept.strict")
  ret i64 %r
}
declare double @llvm.experimental.constrained.sitofp.f64.i64(i64, metadata, metadata)
declare i64 @llvm.experimental.constrained.fptosi.i64.f64(double, metadata)
define i64 @signed_to64(i64 %value) strictfp {
; CHECK-LABEL: signed_to64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatdidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %f = call double @llvm.experimental.constrained.sitofp.f64.i64(i64 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %r = bitcast double %f to i64
  ret i64 %r
}
define i64 @signed_from64(double %value) strictfp {
; CHECK-LABEL: signed_from64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixdfdi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %r = call i64 @llvm.experimental.constrained.fptosi.i64.f64(double %value, metadata !"fpexcept.strict")
  ret i64 %r
}
declare double @llvm.experimental.constrained.uitofp.f64.i64(i64, metadata, metadata)
declare i64 @llvm.experimental.constrained.fptoui.i64.f64(double, metadata)
define i64 @unsigned_to64(i64 %value) strictfp {
; CHECK-LABEL: unsigned_to64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatundidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %f = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %r = bitcast double %f to i64
  ret i64 %r
}
define i64 @unsigned_from64(double %value) strictfp {
; CHECK-LABEL: unsigned_from64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunsdfdi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %r = call i64 @llvm.experimental.constrained.fptoui.i64.f64(double %value, metadata !"fpexcept.strict")
  ret i64 %r
}
