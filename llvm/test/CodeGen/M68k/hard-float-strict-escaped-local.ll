; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: opt -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -passes='default<O2>' -S < %s | llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -print-after=verify -o /dev/null < %s 2>&1 | FileCheck %s --check-prefix=IR
; IR-LABEL: define {{.*}} @escaped32(
; IR: store i32 {{.*}} !tbaa
; IR: call void @capture32
; IR: load i32{{.*}} !tbaa
; IR: call void @mutate32
; IR: load i32{{.*}} !tbaa

declare void @capture32(ptr)
declare void @capture64(ptr)
declare void @mutate32()
declare void @mutate64()
declare void @record(i32)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)

define float @escaped32(float %x) strictfp {
; CHECK-LABEL: escaped32:
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}capture32
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK: jsr {{.*}}record
; CHECK: jsr {{.*}}mutate32
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_strict_addsf_bits
entry:
  %slot = alloca float, align 4
  %initial = call float @llvm.experimental.constrained.fadd.f32(float %x, float 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store float %initial, ptr %slot, align 4, !tbaa !0
  call void @capture32(ptr %slot)
  %first = load float, ptr %slot, align 4, !tbaa !0
  %n = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %first, metadata !"fpexcept.strict")
  call void @record(i32 %n)
  call void @mutate32()
  %second = load float, ptr %slot, align 4, !tbaa !0
  %r = call float @llvm.experimental.constrained.fadd.f32(float %second, float 2.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
define double @escaped64(double %x) strictfp {
; CHECK-LABEL: escaped64:
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}capture64
; CHECK: jsr {{.*}}mutate64
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_adddf_bits
entry:
  %slot = alloca double, align 4
  %initial = call double @llvm.experimental.constrained.fadd.f64(double %x, double 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store double %initial, ptr %slot, align 4
  call void @capture64(ptr %slot)
  call void @mutate64()
  %second = load double, ptr %slot, align 4
  %r = call double @llvm.experimental.constrained.fadd.f64(double %second, double 2.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

!0 = !{!1, !1, i64 0}
!1 = !{!"float", !2, i64 0}
!2 = !{!"root"}
