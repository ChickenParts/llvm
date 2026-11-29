; RUN: split-file %s %t
; RUN: not --crash llc -mtriple=m68k-linux-gnu -mcpu=M68020 -mattr=+hard-float-abi,+isa-68881 < %t/result_volatile.ll 2>&1 | FileCheck %s --check-prefix=OLD
; RUN: not --crash llc -mtriple=m68k-linux-gnu -mcpu=M68020 -mattr=+hard-float-abi,+isa-68881 < %t/volatile_unaligned_fallback.ll 2>&1 | FileCheck %s --check-prefix=OLD
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/shared_unsupported_user.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/prune_shared_component.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/fma.ll | FileCheck %s --check-prefix=FMA
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/fma.ll | FileCheck %s --check-prefix=FMA
; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/wide_integer.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll | FileCheck %s --check-prefix=ADD
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll | FileCheck %s --check-prefix=ADD
; OLD: M68k Linux hard-float ABI requires M68040 or later
; ERR: M68k hard-float cannot safely lower constrained operation

;--- fma.ll
; FMA-LABEL: fma:
; FMA: jsr {{.*}}__m68k_strict_fmadf_raw
declare double @llvm.experimental.constrained.fma.f64(double, double, double, metadata, metadata)
define i64 @fma(double %a, double %b, double %c) strictfp {
  %r = call double @llvm.experimental.constrained.fma.f64(double %a, double %b, double %c, metadata !"round.dynamic", metadata !"fpexcept.maytrap")
  %bits = bitcast double %r to i64
  ret i64 %bits
}

;--- wide_integer.ll
declare double @llvm.experimental.constrained.sitofp.f64.i128(i128, metadata, metadata)
define double @wide_integer(i128 %a) strictfp {
  %r = call double @llvm.experimental.constrained.sitofp.f64.i128(i128 %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

;--- maytrap.ll
; ADD-LABEL: maytrap:
; ADD-NOT: fmove
; ADD: jsr {{.*}}__m68k_strict_addsf_raw
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define i32 @maytrap(float %a, float %b) strictfp {
  %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.maytrap")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

;--- volatile_unaligned_fallback.ll
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare void @consume_float(float)

define i32 @volatile_unaligned_fallback(ptr %p) strictfp {
  %x = load volatile float, ptr %p, align 1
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

;--- result_volatile.ll
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
define void @result_volatile(double %a, double %b, ptr %out) strictfp {
  %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store volatile double %r, ptr %out, align 1
  ret void
}
