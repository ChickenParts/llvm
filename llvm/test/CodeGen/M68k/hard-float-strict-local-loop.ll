; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: opt -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -passes='default<O2>' -S < %s | llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi | FileCheck %s

declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.fsub.f64(double, double, metadata, metadata)
define float @loop32(float %a, i32 %n) strictfp {
; CHECK-LABEL: loop32:
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK: jsr {{.*}}__m68k_strict_rawsf_to_fp_exact
entry:
  %slot = alloca float, align 4
  store float %a, ptr %slot, align 4
  br label %loop
loop:
  %i = phi i32 [%n, %entry], [%next, %body]
  %cond = icmp sgt i32 %i, 0
  br i1 %cond, label %body, label %done
body:
  %x = load float, ptr %slot, align 4
  %y = call float @llvm.experimental.constrained.fadd.f32(float %x, float 2.500000e-01, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store float %y, ptr %slot, align 4
  %next = sub i32 %i, 1
  br label %loop
done:
  %v = load float, ptr %slot, align 4
  ret float %v
}
define double @loop64(double %a, i32 %n) strictfp {
; CHECK-LABEL: loop64:
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK: jsr {{.*}}__m68k_strict_rawdf_to_fp_exact
entry:
  %slot = alloca double, align 8
  store double %a, ptr %slot, align 8
  br label %loop
loop:
  %i = phi i32 [%n, %entry], [%next, %body]
  %cond = icmp sgt i32 %i, 0
  br i1 %cond, label %body, label %done
body:
  %x = load double, ptr %slot, align 8
  %y = call double @llvm.experimental.constrained.fsub.f64(double %x, double 2.500000e-01, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store double %y, ptr %slot, align 8
  %next = sub i32 %i, 1
  br label %loop
done:
  %v = load double, ptr %slot, align 8
  ret double %v
}
