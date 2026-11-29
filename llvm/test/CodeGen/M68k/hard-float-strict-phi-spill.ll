; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: opt -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -passes='default<O2>' -S < %s | llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi | FileCheck %s

declare i1 @llvm.experimental.constrained.fcmps.f32(float, float, metadata, metadata)
declare i1 @llvm.experimental.constrained.fcmps.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
define float @phi32(float %x) strictfp {
; CHECK-LABEL: phi32:
; CHECK: jsr {{.*}}__m68k_strict_cmpsf_bits
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_strict_addsf_bits
  %slot = alloca float, align 4
  %cond = call i1 @llvm.experimental.constrained.fcmps.f32(float %x, float 0.0, metadata !"olt", metadata !"fpexcept.strict")
  br i1 %cond, label %one, label %two
one:
  br label %end
two:
  %neg = fneg float %x
  br label %end
end:
  %v = phi float [ %x, %one ], [ %neg, %two ]
  store float %v, ptr %slot
  %read = load float, ptr %slot
  %r = call float @llvm.experimental.constrained.fadd.f32(float %read, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
define double @phi64(double %x) strictfp {
; CHECK-LABEL: phi64:
; CHECK: jsr {{.*}}__m68k_strict_cmpdf_bits
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_adddf_bits
  %slot = alloca double, align 4
  %cond = call i1 @llvm.experimental.constrained.fcmps.f64(double %x, double 0.0, metadata !"olt", metadata !"fpexcept.strict")
  br i1 %cond, label %one, label %two
one:
  br label %end
two:
  %neg = fneg double %x
  br label %end
end:
  %v = phi double [ %x, %one ], [ %neg, %two ]
  store double %v, ptr %slot
  %read = load double, ptr %slot
  %r = call double @llvm.experimental.constrained.fadd.f64(double %read, double 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}
define float @select32(float %x, i1 %choose) strictfp {
; CHECK-LABEL: select32:
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_strict_addsf_bits
  %slot = alloca float, align 4
  %neg = fneg float %x
  %v = select i1 %choose, float %x, float %neg
  store float %v, ptr %slot
  %read = load float, ptr %slot
  %r = call float @llvm.experimental.constrained.fadd.f32(float %read, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
define float @sign32(float %x) strictfp {
; CHECK-LABEL: sign32:
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_strict_addsf_bits
  %slot = alloca float, align 4
  %v = fneg float %x
  store float %v, ptr %slot
  %read = load float, ptr %slot
  %r = call float @llvm.experimental.constrained.fadd.f32(float %read, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
