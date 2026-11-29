; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s

declare double @llvm.experimental.constrained.fma.f64(double, double, double, metadata, metadata)

define i64 @fma_df_bits(double %a, double %b, double %c) strictfp {
; CHECK-LABEL: fma_df_bits:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_fmadf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
  %r = call double @llvm.experimental.constrained.fma.f64(double %a, double %b, double %c, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  ret i64 %bits
}

define void @fma_df_store(double %a, double %b, double %c, ptr %out) strictfp {
; CHECK-LABEL: fma_df_store:
; CHECK: jsr {{.*}}__m68k_strict_fmadf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
  %r = call double @llvm.experimental.constrained.fma.f64(double %a, double %b, double %c, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store double %r, ptr %out, align 8
  ret void
}

define double @fma_df_return(double %a, double %b, double %c) strictfp {
; CHECK-LABEL: fma_df_return:
; CHECK: jsr {{.*}}__m68k_strict_fmadf_raw
; CHECK: jsr {{.*}}__m68k_strict_rawdf_to_fp
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
  %r = call double @llvm.experimental.constrained.fma.f64(double %a, double %b, double %c, metadata !"round.downward", metadata !"fpexcept.strict")
  ret double %r
}

define void @fma_df_unused(double %a, double %b, double %c) strictfp {
; CHECK-LABEL: fma_df_unused:
; CHECK: jsr {{.*}}__m68k_strict_fmadf_raw
; CHECK-NOT: __m68k_strict_rawdf_to_fp
; CHECK: rts
  %unused = call double @llvm.experimental.constrained.fma.f64(double %a, double %b, double %c, metadata !"round.towardzero", metadata !"fpexcept.strict")
  ret void
}

define i64 @fma_df_nearest_away(double %a, double %b, double %c) strictfp {
; CHECK-LABEL: fma_df_nearest_away:
; CHECK: jsr {{.*}}__m68k_strict_fmadf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
  %r = call double @llvm.experimental.constrained.fma.f64(double %a, double %b, double %c, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  ret i64 %bits
}

define i64 @fma_df_chain(double %a, double %b, double %c, double %d) strictfp {
; CHECK-LABEL: fma_df_chain:
; CHECK-COUNT-2: jsr {{.*}}__m68k_strict_fmadf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
  %first = call double @llvm.experimental.constrained.fma.f64(double %a, double %b, double %c, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %second = call double @llvm.experimental.constrained.fma.f64(double %first, double %d, double %c, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %second to i64
  ret i64 %bits
}

define i64 @fma_df_select_load(double %a, double %b, ptr %source, i1 %choose_a) strictfp {
; CHECK-LABEL: fma_df_select_load:
; CHECK: jsr {{.*}}__m68k_strict_fmadf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
  %loaded = load double, ptr %source, align 8
  %selected = select i1 %choose_a, double %a, double %loaded
  %r = call double @llvm.experimental.constrained.fma.f64(double %selected, double %b, double %loaded, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  ret i64 %bits
}

define i64 @fma_df_phi_load(double %a, double %b, double %c, ptr %left_ptr, ptr %right_ptr, i1 %condition) strictfp {
; CHECK-LABEL: fma_df_phi_load:
; CHECK: jsr {{.*}}__m68k_strict_fmadf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
entry:
  br i1 %condition, label %left, label %right
left:
  %left_value = load double, ptr %left_ptr, align 8
  br label %merge
right:
  %right_value = load double, ptr %right_ptr, align 8
  br label %merge
merge:
  %selected = phi double [ %left_value, %left ], [ %right_value, %right ]
  %r = call double @llvm.experimental.constrained.fma.f64(double %selected, double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  ret i64 %bits
}
