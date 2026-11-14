; RUN: split-file %s %t
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/result_escape.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/result_volatile.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/mixed_uses.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/selected_mixed.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/volatile_double_fallback.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/volatile_unaligned_fallback.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/shared_unsupported_user.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/prune_shared_component.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/remainder.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/wide_integer.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -O0 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/selected_return.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/int_mixed.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %t/mixed_uses.ll -o /dev/null
; ERR: M68k hard-float cannot safely lower constrained operation

;--- int_mixed.ll
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare void @consume_float(float)
define i32 @int_mixed(i32 %x) strictfp {
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @consume_float(float %f)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %i
}

;--- selected_return.ll
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define float @selected_return(i1 %c, float %a, float %b, ptr %out) strictfp {
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %y = select i1 %c, float %x, float %a
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %y, metadata !"fpexcept.strict")
  store i32 %r, ptr %out
  ret float %y
}

;--- remainder.ll
declare double @llvm.experimental.constrained.frem.f64(double, double, metadata, metadata)
define double @remainder(double %a, double %b) strictfp {
  %r = call double @llvm.experimental.constrained.frem.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

;--- wide_integer.ll
declare double @llvm.experimental.constrained.sitofp.f64.i64(i64, metadata, metadata)
define double @wide_integer(i64 %a) strictfp {
  %r = call double @llvm.experimental.constrained.sitofp.f64.i64(i64 %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

;--- maytrap.ll
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @maytrap(float %a, float %b) strictfp {
  %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.maytrap")
  ret float %r
}

;--- mixed_uses.ll
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare void @consume_float(float)

define i32 @mixed_uses(float %x) strictfp {
  %a = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  call void @consume_float(float %x)
  ret i32 %a
}

;--- selected_mixed.ll
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare void @consume_float(float)

define i32 @selected_mixed(i1 %c, float %a, float %b) strictfp {
  %x = select i1 %c, float %a, float %b
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  call void @consume_float(float %a)
  ret i32 %r
}

;--- volatile_double_fallback.ll
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare void @consume_float(float)

define i32 @volatile_double_fallback(ptr %p) strictfp {
  %x = load volatile double, ptr %p, align 8
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}

;--- volatile_unaligned_fallback.ll
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare void @consume_float(float)

define i32 @volatile_unaligned_fallback(ptr %p) strictfp {
  %x = load volatile float, ptr %p, align 2
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

;--- shared_unsupported_user.ll
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare void @consume_float(float)

define i32 @shared_unsupported_user(double %a, double %b) strictfp {
  %other = fadd double %b, 1.000000e+00
  %x = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %a, metadata !"fpexcept.strict")
  %c = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %other, metadata !"olt", metadata !"fpexcept.strict")
  %z = zext i1 %c to i32
  %r = add i32 %x, %z
  ret i32 %r
}

;--- prune_shared_component.ll
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare void @consume_float(float)

define i32 @prune_shared_component(double %a, double %b, double %c, i1 %pick) strictfp {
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

;--- result_escape.ll
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
declare void @consume_double(double)
define void @result_escape(double %a, double %b) strictfp {
  %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @consume_double(double %r)
  ret void
}

;--- result_volatile.ll
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
define void @result_volatile(double %a, double %b, ptr %out) strictfp {
  %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store volatile double %r, ptr %out
  ret void
}
