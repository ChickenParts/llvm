; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu < %s | FileCheck %s --check-prefix=NEXT
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR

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
; HARD: jsr __m68k_strict_adddf_bits
; HARD: jsr __m68k_strict_fixdfsi_bits
; HARD: jsr __m68k_strict_sqrtdf_bits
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

define i32 @phi_loads(i1 %c, ptr %p, ptr %q) strictfp {
; HARD-LABEL: phi_loads:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
  br i1 %c, label %left, label %right
left:
  %a = load float, ptr %p, align 4
  store i32 0, ptr %p, align 4
  br label %join
right:
  %b = load float, ptr %q, align 4
  br label %join
join:
  %x = phi float [ %a, %left ], [ %b, %right ]
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @phi_loads_double(i1 %c, ptr %p, ptr %q) strictfp {
; HARD-LABEL: phi_loads_double:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixdfsi_bits
  br i1 %c, label %left, label %right
left:
  %a = load double, ptr %p, align 8
  store i64 0, ptr %p, align 8
  br label %join
right:
  %b = load double, ptr %q, align 8
  br label %join
join:
  %x = phi double [ %a, %left ], [ %b, %right ]
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @loop_phi(i1 %choose, float %a, float %b) noinline optnone strictfp {
; HARD-LABEL: loop_phi:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
  br label %loop
loop:
  %i = phi i32 [ 0, %0 ], [ %nexti, %loop ]
  %x = phi float [ %a, %0 ], [ %next, %loop ]
  %next = select i1 %choose, float %b, float %x
  %nexti = add i32 %i, 1
  %again = icmp ult i32 %nexti, 2
  br i1 %again, label %loop, label %exit
exit:
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @loop_phi_double(i1 %choose, double %a, double %b) noinline optnone strictfp {
; HARD-LABEL: loop_phi_double:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixunsdfsi_bits
  br label %loop
loop:
  %i = phi i32 [ 0, %0 ], [ %nexti, %loop ]
  %x = phi double [ %a, %0 ], [ %next, %loop ]
  %next = select i1 %choose, double %b, double %x
  %nexti = add i32 %i, 1
  %again = icmp ult i32 %nexti, 2
  br i1 %again, label %loop, label %exit
exit:
  %r = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @optnone_read_fpsr(float %a, ptr %status) noinline optnone strictfp {
; HARD-LABEL: optnone_read_fpsr:
; HARD-NOT: fmove.s
; HARD: fmove.l %fpsr
; HARD: jsr __m68k_strict_fixsfsi_bits
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %a, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @volatile_float(ptr %p) strictfp {
; HARD-LABEL: volatile_float:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
; MIR-LABEL: name: volatile_float
; MIR: volatile load (s32)
; MIR-NOT: volatile load
  %x = load volatile float, ptr %p, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @mixed_copy(ptr %p, ptr %out, ptr %raw) noinline optnone strictfp {
; HARD-LABEL: mixed_copy:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
  %x = load float, ptr %p, align 4
  store float %x, ptr %out, align 4
  %bits = bitcast float %x to i32
  store i32 %bits, ptr %raw, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @mixed_volatile_store(float %x, ptr %out) strictfp {
; HARD-LABEL: mixed_volatile_store:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
; MIR-LABEL: name: mixed_volatile_store
; MIR: volatile store (s32)
; MIR-NOT: volatile store
  store volatile float %x, ptr %out, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @volatile_loop(ptr %p, i1 %choose) noinline optnone strictfp {
; HARD-LABEL: volatile_loop:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
; MIR-LABEL: name: volatile_loop
; MIR: volatile load (s32)
; MIR-NOT: volatile load
  %a = load volatile float, ptr %p, align 4
  br label %loop
loop:
  %i = phi i32 [ 0, %0 ], [ %nexti, %loop ]
  %x = phi float [ %a, %0 ], [ %next, %loop ]
  %next = select i1 %choose, float %a, float %x
  %nexti = add i32 %i, 1
  %again = icmp ult i32 %nexti, 2
  br i1 %again, label %loop, label %exit
exit:
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @volatile_double_fallback(ptr %p) strictfp {
; HARD-LABEL: volatile_double_fallback:
; HARD-NOT: __m68k_strict_fixdfsi_bits
; HARD: jsr __fixdfsi
; MIR-LABEL: name: volatile_double_fallback
  %x = load volatile double, ptr %p, align 8
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @volatile_unaligned_fallback(ptr %p) strictfp {
; HARD-LABEL: volatile_unaligned_fallback:
; HARD-NOT: __m68k_strict_fixsfsi_bits
; HARD: jsr __fixsfsi
  %x = load volatile float, ptr %p, align 2
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @atomic_float(ptr %p) strictfp {
; HARD-LABEL: atomic_float:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
; MIR-LABEL: name: atomic_float
; MIR: load seq_cst (s32)
; MIR-NOT: load seq_cst (s32)
  %x = load atomic float, ptr %p seq_cst, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @atomic_float_copy(ptr %p, ptr %out) noinline optnone strictfp {
; HARD-LABEL: atomic_float_copy:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
; MIR-LABEL: name: atomic_float_copy
; MIR: load seq_cst (s32)
; MIR-NOT: load seq_cst (s32)
; MIR: store seq_cst (s32)
; MIR-NOT: store seq_cst (s32)
  %x = load atomic float, ptr %p seq_cst, align 4
  store atomic float %x, ptr %out seq_cst, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @mixed_copy_double(ptr %p, ptr %out, ptr %raw) strictfp {
; HARD-LABEL: mixed_copy_double:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixdfsi_bits
  %x = load double, ptr %p, align 8
  store double %x, ptr %out, align 8
  %bits = bitcast double %x to i64
  store i64 %bits, ptr %raw, align 8
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @freeze_float(float %x) noinline optnone strictfp {
; HARD-LABEL: freeze_float:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixunssfsi_bits
  %frozen = freeze float %x
  %a = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %frozen, metadata !"fpexcept.strict")
  %b = call i32 @llvm.experimental.constrained.fptoui.i32.f32(float %frozen, metadata !"fpexcept.strict")
  %sum = add i32 %a, %b
  ret i32 %sum
}

define i32 @freeze_double(double %x) strictfp {
; HARD-LABEL: freeze_double:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixdfsi_bits
  %frozen = freeze double %x
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %frozen, metadata !"fpexcept.strict")
  ret i32 %r
}
