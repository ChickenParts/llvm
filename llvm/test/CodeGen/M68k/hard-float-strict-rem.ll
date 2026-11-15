; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s

declare float @llvm.experimental.constrained.frem.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.frem.f64(double, double, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptoui.i32.f32(float, metadata)
declare void @consume_float(float)
declare float @produce_float(i32)

define i32 @rem_sf_bits(float %a, float %b) strictfp {
; CHECK-LABEL: rem_sf_bits:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_remsf_raw
; CHECK-NOT: fmove
; CHECK-NOT: frem
; CHECK-NOT: fmod
; CHECK: rts
  %r = call float @llvm.experimental.constrained.frem.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

define i64 @rem_df_bits(double %a, double %b) strictfp {
; CHECK-LABEL: rem_df_bits:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_remdf_raw
; CHECK-NOT: fmove
; CHECK-NOT: frem
; CHECK-NOT: fmod
; CHECK: rts
  %r = call double @llvm.experimental.constrained.frem.f64(double %a, double %b, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  ret i64 %bits
}

define void @rem_sf_store(float %a, float %b, ptr %out) strictfp {
; CHECK-LABEL: rem_sf_store:
; CHECK: jsr {{.*}}__m68k_strict_remsf_raw
; CHECK-NOT: fmove.s
; CHECK: rts
  %r = call float @llvm.experimental.constrained.frem.f32(float %a, float %b, metadata !"round.tonearest", metadata !"fpexcept.strict")
  store float %r, ptr %out, align 4
  ret void
}

define void @rem_df_store(double %a, double %b, ptr %out) strictfp {
; CHECK-LABEL: rem_df_store:
; CHECK: jsr {{.*}}__m68k_strict_remdf_raw
; CHECK-NOT: fmove.d
; CHECK: rts
  %r = call double @llvm.experimental.constrained.frem.f64(double %a, double %b, metadata !"round.towardzero", metadata !"fpexcept.strict")
  store double %r, ptr %out, align 8
  ret void
}

define void @rem_sf_call(float %a, float %b) strictfp {
; CHECK-LABEL: rem_sf_call:
; CHECK: jsr {{.*}}__m68k_strict_remsf_raw
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}consume_float
; CHECK-NOT: fmove.s
; CHECK: rts
  %r = call float @llvm.experimental.constrained.frem.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @consume_float(float %r)
  ret void
}

define i32 @rem_sf_call_result(i32 %x, float %b) strictfp {
; CHECK-LABEL: rem_sf_call_result:
; CHECK: jsr {{.*}}produce_float
; CHECK: fmovem.x %fp0,
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK: jsr {{.*}}__m68k_strict_remsf_raw
; CHECK-NOT: fmove.s
; CHECK: rts
  %a = call float @produce_float(i32 %x)
  %r = call float @llvm.experimental.constrained.frem.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

define float @rem_sf_return(float %a, float %b) strictfp {
; CHECK-LABEL: rem_sf_return:
; CHECK: jsr {{.*}}__m68k_strict_remsf_raw
; CHECK: jsr {{.*}}__m68k_strict_rawsf_to_fp
; CHECK-NOT: frem
; CHECK-NOT: fmod
; CHECK: rts
  %r = call float @llvm.experimental.constrained.frem.f32(float %a, float %b, metadata !"round.downward", metadata !"fpexcept.strict")
  ret float %r
}

define double @rem_df_return(double %a, double %b) strictfp {
; CHECK-LABEL: rem_df_return:
; CHECK: jsr {{.*}}__m68k_strict_remdf_raw
; CHECK: jsr {{.*}}__m68k_strict_rawdf_to_fp
; CHECK-NOT: frem
; CHECK-NOT: fmod
; CHECK: rts
  %r = call double @llvm.experimental.constrained.frem.f64(double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
  ret double %r
}

define i32 @rem_sf_shared(float %a, float %b, ptr %out) strictfp {
; CHECK-LABEL: rem_sf_shared:
; CHECK-COUNT-1: jsr {{.*}}__m68k_strict_remsf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK: jsr {{.*}}__m68k_strict_fixunssfsi_bits
; CHECK-NOT: fmove.s
; CHECK: rts
  %r = call float @llvm.experimental.constrained.frem.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %si = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %r, metadata !"fpexcept.strict")
  %ui = call i32 @llvm.experimental.constrained.fptoui.i32.f32(float %r, metadata !"fpexcept.strict")
  store i32 %ui, ptr %out, align 4
  ret i32 %si
}

define i32 @rem_sf_select(i1 %pick, float %a, float %b, float %d) strictfp {
; CHECK-LABEL: rem_sf_select:
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_strict_remsf_raw
; CHECK-NOT: fmove.s
; CHECK: rts
  %x = select i1 %pick, float %a, float %b
  %r = call float @llvm.experimental.constrained.frem.f32(float %x, float %d, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

define i64 @rem_df_phi(i1 %pick, double %a, double %b, double %d) strictfp {
; CHECK-LABEL: rem_df_phi:
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_remdf_raw
; CHECK-NOT: fmove.d
; CHECK: rts
entry:
  br i1 %pick, label %left, label %right
left:
  br label %join
right:
  br label %join
join:
  %x = phi double [ %a, %left ], [ %b, %right ]
  %r = call double @llvm.experimental.constrained.frem.f64(double %x, double %d, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  ret i64 %bits
}

define float @rem_sf_strict_return(float %a, float %b, ptr %out) strictfp {
; CHECK-LABEL: rem_sf_strict_return:
; CHECK: jsr {{.*}}__m68k_strict_remsf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK: jsr {{.*}}__m68k_strict_rawsf_to_fp
; CHECK: rts
  %r = call float @llvm.experimental.constrained.frem.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %integer = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %r, metadata !"fpexcept.strict")
  store i32 %integer, ptr %out, align 4
  ret float %r
}

define void @rem_df_unused(double %a, double %b) strictfp {
; CHECK-LABEL: rem_df_unused:
; CHECK: jsr {{.*}}__m68k_strict_remdf_raw
; CHECK-NOT: __m68k_strict_rawdf_to_fp
; CHECK-NOT: fmove.d
; CHECK: rts
  %unused = call double @llvm.experimental.constrained.frem.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}
