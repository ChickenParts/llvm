; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -filetype=obj -o %t.o < %s

declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare i1 @llvm.experimental.constrained.fcmps.f64(double, double, metadata, metadata)

define i1 @quiet_less(double %a, double %b) strictfp {
; CHECK-LABEL: quiet_less:
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_cmpdf_bits
; CHECK: rts
  %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
  ret i1 %r
}

define void @signaling_less_unused(double %a, double %b) strictfp {
; CHECK-LABEL: signaling_less_unused:
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_cmpdf_bits
; CHECK: rts
  %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
  ret void
}

declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
define i32 @shared_strict_user(double %a, double %b) strictfp {
; CHECK-LABEL: shared_strict_user:
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_cmpdf_bits
  %x = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %a, metadata !"fpexcept.strict")
  %c = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
  %z = zext i1 %c to i32
  %r = add i32 %x, %z
  ret i32 %r
}

define i32 @shared_unsupported_user(double %a, double %b) strictfp {
; CHECK-LABEL: shared_unsupported_user:
; CHECK-NOT: __m68k_strict_fixdfsi_bits
; CHECK-NOT: __m68k_strict_cmpdf_bits
; CHECK: jsr {{.*}}__m68k_cmpdf2
  %other = fadd double %b, 1.000000e+00
  %x = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %a, metadata !"fpexcept.strict")
  %c = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %other, metadata !"olt", metadata !"fpexcept.strict")
  %z = zext i1 %c to i32
  %r = add i32 %x, %z
  ret i32 %r
}

define i32 @prune_shared_component(double %a, double %b, double %c, i1 %pick) strictfp {
; CHECK-LABEL: prune_shared_component:
; CHECK-NOT: __m68k_strict_fixdfsi_bits
; CHECK-NOT: __m68k_strict_cmpdf_bits
; CHECK: jsr {{.*}}__m68k_cmpdf2
  %selected = select i1 %pick, double %a, double %b
  %bad = fadd double %c, 1.000000e+00
  %x = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %a, metadata !"fpexcept.strict")
  %p = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %selected, metadata !"olt", metadata !"fpexcept.strict")
  %q = call i1 @llvm.experimental.constrained.fcmp.f64(double %selected, double %bad, metadata !"olt", metadata !"fpexcept.strict")
  %pz = zext i1 %p to i32
  %qz = zext i1 %q to i32
  %sum = add i32 %x, %pz
  %result = add i32 %sum, %qz
  ret i32 %result
}
