; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -filetype=obj -o %t.o < %s

declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.fsub.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.fmul.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.fdiv.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.sqrt.f64(double, metadata, metadata)

define void @unused_add(double %a, double %b) strictfp {
; CHECK-LABEL: unused_add:
; CHECK: jsr {{.*}}__m68k_strict_adddf_bits
; CHECK: rts
  %v = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}

define void @unused_sub(float %a, float %b) strictfp {
; CHECK-LABEL: unused_sub:
; CHECK: jsr {{.*}}__m68k_strict_addsf_bits
; CHECK: rts
  %v = call float @llvm.experimental.constrained.fsub.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}

define void @unused_sqrt(double %a) strictfp {
; CHECK-LABEL: unused_sqrt:
; CHECK: jsr {{.*}}__m68k_strict_sqrtdf_bits
; CHECK: rts
  %v = call double @llvm.experimental.constrained.sqrt.f64(double %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}

define void @unused_mul(double %a, double %b) strictfp {
; CHECK-LABEL: unused_mul:
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_muldivdf_bits
  %v = call double @llvm.experimental.constrained.fmul.f64(double %a, double %b, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  ret void
}

define void @unused_div(float %a, float %b) strictfp {
; CHECK-LABEL: unused_div:
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_strict_muldivsf_bits
  %v = call float @llvm.experimental.constrained.fdiv.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}

define void @ordered_exceptions(double %a, double %b) strictfp {
; CHECK-LABEL: ordered_exceptions:
; CHECK: jsr {{.*}}__m68k_strict_adddf_bits
; CHECK: jsr {{.*}}__m68k_strict_sqrtdf_bits
; CHECK: rts
  %sum = call double @llvm.experimental.constrained.fadd.f64(double %a, double %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %root = call double @llvm.experimental.constrained.sqrt.f64(double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}
