; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: opt -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -passes='default<O2>' -S < %s | llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi | FileCheck %s

declare float @source32(float)
declare double @source64(double)
declare void @observe()
declare void @llvm.lifetime.start.p0(ptr captures(none))
declare void @llvm.lifetime.end.p0(ptr captures(none))
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
define float @reuse32(float %x) strictfp {
; CHECK-LABEL: reuse32:
; CHECK-COUNT-1: jsr {{.*}}source32
; CHECK-NOT: fmove.s
; CHECK: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK: jsr {{.*}}observe
; CHECK: jsr {{.*}}__m68k_strict_addsf_bits
  %slot = alloca float, align 4
  call void @llvm.lifetime.start.p0(ptr %slot)
  %a = call float @source32(float %x)
  store float %a, ptr %slot, align 4
  call void @observe()
  %b = load float, ptr %slot, align 4
  %c = load float, ptr %slot, align 4
  %r = call float @llvm.experimental.constrained.fadd.f32(float %b, float %c, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @llvm.lifetime.end.p0(ptr %slot)
  ret float %r
}
define double @reuse64(double %x) strictfp {
; CHECK-LABEL: reuse64:
; CHECK-COUNT-1: jsr {{.*}}source64
; CHECK-NOT: fmove.d
; CHECK: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_fp80_to_df_bits
; CHECK: jsr {{.*}}observe
; CHECK: jsr {{.*}}__m68k_strict_adddf_bits
  %slot = alloca double, align 8
  call void @llvm.lifetime.start.p0(ptr %slot)
  %a = call double @source64(double %x)
  store double %a, ptr %slot, align 8
  call void @observe()
  %b = load double, ptr %slot, align 8
  %c = load double, ptr %slot, align 8
  %r = call double @llvm.experimental.constrained.fadd.f64(double %b, double %c, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @llvm.lifetime.end.p0(ptr %slot)
  ret double %r
}
define float @multi32(float %x) strictfp {
; CHECK-LABEL: multi32:
; CHECK: jsr {{.*}}source32
; CHECK-NOT: jsr {{.*}}source32
; CHECK: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK: jsr {{.*}}observe
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK: jsr {{.*}}observe
; CHECK: jsr {{.*}}__m68k_strict_addsf_bits
; CHECK-NOT: jsr {{.*}}source32
; CHECK: rts
  %slot = alloca float, align 4
  %result.slot = alloca float, align 4
  %a = call float @source32(float %x)
  store float %a, ptr %slot, align 4
  call void @observe()
  %v = load float, ptr %slot, align 4
  %r1 = call float @llvm.experimental.constrained.fadd.f32(float %v, float %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store float %r1, ptr %result.slot, align 4
  call void @observe()
  %v2 = load float, ptr %slot, align 4
  %first = load float, ptr %result.slot, align 4
  %r2 = call float @llvm.experimental.constrained.fadd.f32(float %v2, float %first, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r2
}
