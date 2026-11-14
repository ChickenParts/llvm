; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
declare double @llvm.experimental.constrained.sitofp.f64.i32(i32, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i32(i32, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptoui.i32.f64(double, metadata)
declare void @take(double)

define i64 @signed_bits(i32 %v) strictfp {
; CHECK-LABEL: signed_bits:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %f = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  ret i64 %bits
}

define i32 @unsigned_consumer(i32 %v, ptr %p) strictfp {
; CHECK-LABEL: unsigned_consumer:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsidf_raw
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunsdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.upward", metadata !"fpexcept.strict")
  store double %f, ptr %p, align 4
  %r = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %f, metadata !"fpexcept.strict")
  ret i32 %r
}

define void @phi_call(i1 %choose, i32 %v) strictfp {
; CHECK-LABEL: phi_call:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsidf_raw
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsidf_raw
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}take
; CHECK-NOT: fmove.
; CHECK: rts
  br i1 %choose, label %unsigned, label %signed
unsigned:
  %u = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
signed:
  %s = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %v, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  br label %join
join:
  %f = phi double [%u, %unsigned], [%s, %signed]
  call void @take(double %f)
  ret void
}

; Retain the existing standalone path for an explicit ordinary-arithmetic
; consumer. It must not be confused with the rejected raw call graph control.
define double @ordinary_arithmetic(i32 %v, double %x) strictfp {
; CHECK-LABEL: ordinary_arithmetic:
; CHECK: jsr {{.*}}__m68k_strict_floatsidf{{($|@)}}
  %f = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %sum = fadd double %f, %x
  ret double %sum
}
