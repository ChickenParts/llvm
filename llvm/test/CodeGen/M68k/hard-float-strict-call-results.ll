; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s

declare float @produce_float(i32)
declare double @produce_double(i32)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare void @observe()

define i32 @result32(i32 %x) strictfp {
; CHECK-LABEL: result32:
; CHECK: jsr {{.*}}produce_float
; CHECK-NOT: fmove.
; CHECK: fmovem.x %fp0,
; CHECK: fmove.l %fpcr,
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK: rts
  %f = call float @produce_float(i32 %x)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @result64(i32 %x) strictfp {
; CHECK-LABEL: result64:
; CHECK: jsr {{.*}}produce_double
; CHECK-NOT: fmove.
; CHECK: fmovem.x %fp0,
; CHECK: fmove.l %fpcr,
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_fp80_to_df_bits
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK: rts
  %f = call double @produce_double(i32 %x)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %f, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @indirect_result(ptr %fn) strictfp {
; CHECK-LABEL: indirect_result:
; CHECK: jsr
; CHECK-NOT: fmove.
; CHECK: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK: rts
  %f = call float %fn(i32 1)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %r
}

; A later call overwrites FP0. Capture both values at their own definitions.
define i32 @two_results() strictfp {
; CHECK-LABEL: two_results:
; CHECK: jsr {{.*}}produce_float
; CHECK: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK: jsr {{.*}}produce_float
; CHECK: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
  %a = call float @produce_float(i32 1)
  %b = call float @produce_float(i32 2)
  %ai = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %a, metadata !"fpexcept.strict")
  %bi = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %b, metadata !"fpexcept.strict")
  %r = add i32 %ai, %bi
  ret i32 %r
}

define i32 @result_phi(i1 %pick) strictfp {
; CHECK-LABEL: result_phi:
; CHECK-COUNT-2: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
  br i1 %pick, label %left, label %right
left:
  %a = call float @produce_float(i32 1)
  br label %join
right:
  %b = call float @produce_float(i32 2)
  br label %join
join:
  %f = phi float [%a, %left], [%b, %right]
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %r
}

declare void @consume_values(float, float)
declare float @return_argument(float)
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
define i32 @result_argument(float %x) strictfp {
; CHECK-LABEL: result_argument:
; CHECK: jsr {{.*}}produce_float
; CHECK: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}consume_values
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
  %extra = call float @produce_float(i32 1)
  call void @consume_values(float %x, float %extra)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define void @roundtrip_argument(i32 %x, float %alt, i1 %pick) strictfp {
; CHECK-LABEL: roundtrip_argument:
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK: jsr {{.*}}produce_float
; CHECK: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}consume_values
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %i = bitcast float %f to i32
  %g = bitcast i32 %i to float
  %selected = select i1 %pick, float %g, float %alt
  %extra = call float @produce_float(i32 1)
  call void @consume_values(float %selected, float %extra)
  ret void
}
define i32 @nested_results() strictfp {
; CHECK-LABEL: nested_results:
; CHECK: jsr {{.*}}produce_float
; CHECK: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}return_argument
; CHECK: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
  %a = call float @produce_float(i32 1)
  %b = call float @return_argument(float %a)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %b, metadata !"fpexcept.strict")
  ret i32 %r
}
