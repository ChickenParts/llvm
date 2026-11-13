; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=NEXT

declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i32 @llvm.experimental.constrained.fptoui.i32.f64(double, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptoui.i32.f32(float, metadata)
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
declare double @llvm.experimental.constrained.sqrt.f64(double, metadata, metadata)
declare void @consume_float(float)

define i32 @argument(double %x) strictfp {
; HARD-LABEL: argument:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixdfsi_bits
; NEXT-LABEL: _argument:
; NEXT: jsr ___fixdfsi
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @argument_float(float %x) strictfp {
; HARD-LABEL: argument_float:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @loaded_float(ptr %p) strictfp {
; HARD-LABEL: loaded_float:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixunssfsi_bits
  %x = load float, ptr %p, align 4
  %r = call i32 @llvm.experimental.constrained.fptoui.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @loaded_before_store(ptr %p) strictfp {
; HARD-LABEL: loaded_before_store:
; HARD: move.l ({{.*}}), %d{{[0-7]}}
; HARD: clr.l
; HARD: jsr __m68k_strict_fixsfsi_bits
  %x = load float, ptr %p, align 4
  store i32 0, ptr %p, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @loaded(ptr %p) strictfp {
; HARD-LABEL: loaded:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixunsdfsi_bits
  %x = load double, ptr %p, align 8
  %r = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define void @unused(double %x) strictfp {
; HARD-LABEL: unused:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixdfsi_bits
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret void
}

define void @ordered(double %x, double %y) strictfp {
; HARD-LABEL: ordered:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixdfsi_bits
; HARD: jsr __m68k_strict_fixunsdfsi_bits
  %a = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  %b = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %y, metadata !"fpexcept.strict")
  ret void
}

define void @mixed_order(double %a, double %b, double %x) strictfp {
; HARD-LABEL: mixed_order:
; HARD: fdadd
; HARD: jsr __m68k_strict_fixdfsi_bits
; HARD: fdsqrt
  %sum = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  %root = call double @llvm.experimental.constrained.sqrt.f64(double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}

define i32 @multi_use_float(float %x) strictfp {
; HARD-LABEL: multi_use_float:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixunssfsi_bits
  %a = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  %b = call i32 @llvm.experimental.constrained.fptoui.i32.f32(float %x, metadata !"fpexcept.strict")
  %sum = add i32 %a, %b
  ret i32 %sum
}

define i32 @multi_use_double(double %x) strictfp {
; HARD-LABEL: multi_use_double:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixdfsi_bits
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixunsdfsi_bits
  %a = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  %b = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %x, metadata !"fpexcept.strict")
  %sum = add i32 %a, %b
  ret i32 %sum
}

define i32 @mixed_uses(float %x) strictfp {
; HARD-LABEL: mixed_uses:
; HARD-NOT: __m68k_strict_fixsfsi_bits
; HARD: jsr __fixsfsi
; HARD: jsr consume_float
  %a = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  call void @consume_float(float %x)
  ret i32 %a
}

define i32 @selected_float(i1 %c, float %a, float %b) strictfp {
; HARD-LABEL: selected_float:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
  %x = select i1 %c, float %a, float %b
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @selected_double(i1 %c, double %a, double %b) strictfp {
; HARD-LABEL: selected_double:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixunsdfsi_bits
  %x = select i1 %c, double %a, double %b
  %r = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @selected_mixed(i1 %c, float %a, float %b) strictfp {
; HARD-LABEL: selected_mixed:
; HARD-NOT: __m68k_strict_fixsfsi_bits
; HARD: jsr __fixsfsi
  %x = select i1 %c, float %a, float %b
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  call void @consume_float(float %a)
  ret i32 %r
}

define i32 @phi_float(i1 %c, float %a, float %b) strictfp {
; HARD-LABEL: phi_float:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
  br i1 %c, label %left, label %right
left:
  br label %join
right:
  br label %join
join:
  %x = phi float [ %a, %left ], [ %b, %right ]
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @phi_double(i1 %c, double %a, double %b) strictfp {
; HARD-LABEL: phi_double:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixunsdfsi_bits
  br i1 %c, label %left, label %right
left:
  br label %join
right:
  br label %join
join:
  %x = phi double [ %a, %left ], [ %b, %right ]
  %r = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @raw_load_before_store(ptr %p) {
; HARD-LABEL: raw_load_before_store:
; HARD-NOT: fmove
; HARD: move.l ({{.*}}), %d{{[0-7]}}
; HARD: clr.l
; HARD: rts
  %x = load float, ptr %p, align 4
  store i32 0, ptr %p, align 4
  %bits = bitcast float %x to i32
  ret i32 %bits
}
