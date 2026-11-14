; RUN: llc -O0 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=CONTROL
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=-hard-float-abi < %s | FileCheck %s --check-prefix=CONTROL
; CONTROL-NOT: __m68k_strict_
; CONTROL-LABEL: {{_?}}strict_result_argument:
; CONTROL-NOT: __m68k_strict_

declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @consume_double(double, double)
declare i32 @consume_float(float, float)
declare i32 @consume_varargs(i32, ...)
declare double @unqualified_producer()
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i32(i32, metadata, metadata)

define i32 @strict_result_argument(double %a, double %b) strictfp {
; CHECK-LABEL: strict_result_argument:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}consume_double
; CHECK-NOT: fmove
; CHECK: rts
  %f = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %r = notail call i32 @consume_double(double %f, double %a)
  ret i32 %r
}

define i32 @raw_argument_and_conversion(float %a, float %b, i1 %pick) strictfp {
; CHECK-LABEL: raw_argument_and_conversion:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}consume_float
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove
; CHECK: rts
  %s = select i1 %pick, float %a, float %b
  %observed = notail call i32 @consume_float(float %s, float %b)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %s, metadata !"fpexcept.strict")
  %sum = add i32 %observed, %r
  ret i32 %sum
}

define i32 @indirect_argument(ptr %callee, float %x) strictfp {
; CHECK-LABEL: indirect_argument:
; CHECK-NOT: fmove
; CHECK: jsr
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove
; CHECK: rts
  %seen = notail call i32 %callee(float %x, float %x)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  %sum = add i32 %seen, %r
  ret i32 %sum
}

define i32 @variadic_argument(double %a, double %b) strictfp {
; CHECK-LABEL: variadic_argument:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}consume_varargs
; CHECK-NOT: fmove
; CHECK: rts
  %f = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %r = notail call i32 (i32, ...) @consume_varargs(i32 2, double %f, double %a)
  ret i32 %r
}

define i32 @shared_constant(double %a) strictfp {
; CHECK-LABEL: shared_constant:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}consume_double
; CHECK-NOT: fmove
; CHECK: rts
  %f = call double @llvm.experimental.constrained.fadd.f64(double %a, double 1.0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %r = notail call i32 @consume_double(double %f, double %a)
  ret i32 %r
}

; The same module-uniqued constant has a user outside the strict function.
; That user's other argument must never enter shared_constant's raw graph.
define i32 @unrelated_constant_user() {
  %x = call double @unqualified_producer()
  %r = notail call i32 @consume_double(double 1.0, double %x)
  ret i32 %r
}

define i32 @call_only_phi(float %a, float %b, i1 %pick) strictfp {
; CHECK-LABEL: call_only_phi:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}consume_float
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove
; CHECK: rts
  br i1 %pick, label %left, label %right
left:
  br label %join
right:
  br label %join
join:
  %extra = phi float [%b, %left], [1.0, %right]
  %seen = notail call i32 @consume_float(float %a, float %extra)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %a, metadata !"fpexcept.strict")
  %r = add i32 %seen, %i
  ret i32 %r
}

define i32 @int_result_argument(i32 %a) strictfp {
; CHECK-LABEL: int_result_argument:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}consume_float
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove
; CHECK: rts
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %seen = notail call i32 @consume_float(float %f, float %f)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  %r = add i32 %seen, %i
  ret i32 %r
}

define double @call_and_return(double %a, double %b) strictfp {
; CHECK-LABEL: call_and_return:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}consume_double
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_rawdf_to_fp
; CHECK-NOT: fmove
; CHECK: rts
  %f = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %seen = notail call i32 @consume_double(double %f, double %a)
  ret double %f
}

define i32 @terminal_integer_conversion(i32 %a) strictfp {
; CHECK-LABEL: terminal_integer_conversion:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}consume_float
; CHECK-NOT: fmove
; CHECK: rts
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %seen = notail call i32 @consume_float(float %f, float %f)
  ret i32 %seen
}

; Explicit ordinary arithmetic remains supported by the existing conversion
; helper when the raw graph cannot own that use. It is not a raw call boundary.
define float @legacy_ordinary_arithmetic(i32 %x, float %y) strictfp {
; CHECK-LABEL: legacy_ordinary_arithmetic:
; CHECK: jsr {{.*}}__m68k_strict_floatsisf
; CHECK: rts
  %a = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %b = fadd float %a, %y
  ret float %b
}

define void @integer_roundtrip_select(i32 %x, i1 %pick, float %other) strictfp {
; CHECK-LABEL: integer_roundtrip_select:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}consume_float
; CHECK-NOT: fmove
; CHECK: rts
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %i = bitcast float %f to i32
  %g = bitcast i32 %i to float
  %s = select i1 %pick, float %g, float %other
  %seen = notail call i32 @consume_float(float %s, float %other)
  ret void
}
