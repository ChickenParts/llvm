; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s

declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)

define i32 @chain(float %a, float %b) strictfp {
; CHECK-LABEL: chain:
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK-NOT: fmove.s
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}


declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
declare double @llvm.experimental.constrained.sqrt.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.sqrt.f32(float, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare double @llvm.experimental.constrained.fpext.f64.f32(float, metadata)
declare float @llvm.experimental.constrained.fptrunc.f32.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.fmul.f32(float, float, metadata, metadata)
declare float @llvm.experimental.constrained.fdiv.f32(float, float, metadata, metadata)

define i32 @chain_double(double %a, double %b) strictfp {
; CHECK-LABEL: chain_double:
; CHECK-NOT: fmove.d
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK: jsr {{.*}}__m68k_strict_sqrtdf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
  %x = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %y = call double @llvm.experimental.constrained.sqrt.f64(double %x, metadata !"round.downward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %y, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @chain_width(float %a) strictfp {
; CHECK-LABEL: chain_width:
; CHECK: jsr {{.*}}__m68k_strict_extsfdf_raw
; CHECK: jsr {{.*}}__m68k_strict_truncdfsf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
  %x = call double @llvm.experimental.constrained.fpext.f64.f32(float %a, metadata !"fpexcept.strict")
  %y = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.upward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %y, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @chain_muldiv(float %a, float %b) strictfp {
; CHECK-LABEL: chain_muldiv:
; CHECK: jsr {{.*}}__m68k_strict_muldivsf_raw
; CHECK: jsr {{.*}}__m68k_strict_muldivsf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
  %x = call float @llvm.experimental.constrained.fmul.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %y = call float @llvm.experimental.constrained.fdiv.f32(float %x, float %b, metadata !"round.downward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %y, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @branch_chain(i1 %pick, float %a, float %b) strictfp {
; CHECK-LABEL: branch_chain:
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
entry:
  br i1 %pick, label %left, label %right
left:
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  br label %join
right:
  %y = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
join:
  %z = phi float [ %x, %left ], [ %y, %right ]
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %z, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @loop_chain(float %a, i32 %n) strictfp {
; CHECK-LABEL: loop_chain:
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
entry:
  br label %loop
loop:
  %x = phi float [ %a, %entry ], [ %next, %loop ]
  %i = phi i32 [ 0, %entry ], [ %inc, %loop ]
  %next = call float @llvm.experimental.constrained.fadd.f32(float %x, float 1.000000e+00, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %next, metadata !"fpexcept.strict")
  %inc = add i32 %i, 1
  %more = icmp slt i32 %inc, %n
  br i1 %more, label %loop, label %exit
exit:
  ret i32 %r
}

define float @escape_shared(float %a, float %b, ptr %out) strictfp {
; CHECK-LABEL: escape_shared:
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK: jsr {{.*}}__m68k_strict_rawsf_to_fp
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  store i32 %r, ptr %out
  ret float %x
}

define double @escape_shared_double(double %a, double %b, ptr %out) strictfp {
; CHECK-LABEL: escape_shared_double:
; CHECK: jsr {{.*}}__m68k_strict_adddf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK: jsr {{.*}}__m68k_strict_rawdf_to_fp
  %x = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  store i32 %r, ptr %out
  ret double %x
}

define float @return_selected_results(i1 %c, float %a, float %b, ptr %out) strictfp {
; CHECK-LABEL: return_selected_results:
; CHECK: jsr {{.*}}__m68k_strict_addsf_raw
; CHECK: jsr {{.*}}__m68k_strict_sqrtsf_raw
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK: jsr {{.*}}__m68k_strict_rawsf_to_fp
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %y = call float @llvm.experimental.constrained.sqrt.f32(float %b, metadata !"round.downward", metadata !"fpexcept.strict")
  %z = select i1 %c, float %x, float %y
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %z, metadata !"fpexcept.strict")
  store i32 %r, ptr %out
  ret float %z
}
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)

define i32 @int_to_raw_chain(i32 %x) strictfp {
; CHECK-LABEL: int_to_raw_chain:
; CHECK: jsr __m68k_strict_floatunsisf_raw
; CHECK: jsr __m68k_strict_fixsfsi_bits
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.upward", metadata !"fpexcept.strict")
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %i
}

define i32 @int_to_raw_phi(i1 %pick, i32 %a, i32 %b) strictfp {
; CHECK-LABEL: int_to_raw_phi:
; CHECK: jsr __m68k_strict_floatunsisf_raw
; CHECK: jsr __m68k_strict_fixsfsi_bits
entry:
  br i1 %pick, label %left, label %right
left:
  %x = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %a, metadata !"round.upward", metadata !"fpexcept.strict")
  br label %join
right:
  %y = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %b, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
join:
  %f = phi float [ %x, %left ], [ %y, %right ]
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %i
}
