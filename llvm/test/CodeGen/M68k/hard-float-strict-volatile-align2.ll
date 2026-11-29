; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -print-after=verify < %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=IR
; RUN: opt -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -passes='default<O0>' -S < %s | FileCheck %s --check-prefix=O0IR
; RUN: opt -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -passes='default<O2>' -S < %s | FileCheck %s --check-prefix=O2IR

declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)

define i32 @volatile_load_align2(ptr %p) strictfp {
; HARD-LABEL: volatile_load_align2:
; HARD-NOT: fmove
; HARD: move.l {{\(%a[0-7]\)}}, %d{{[0-7]}}
; HARD-NOT: move.l {{\(%a[0-7]\)}}, %d{{[0-7]}}
; HARD-NOT: move.{{[bw]}}
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
; HARD-NOT: fmove
; MIR-LABEL: name: volatile_load_align2
; MIR: volatile load (s32) from %ir.p, align 2
; MIR-NOT: volatile load
  %value = load volatile float, ptr %p, align 2
  %result = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %value, metadata !"fpexcept.strict")
  ret i32 %result
}

define i32 @volatile_f64_load_align2(ptr %p) strictfp {
; HARD-LABEL: volatile_f64_load_align2:
; HARD-NOT: fmove
; HARD: movem.l {{.*}}, %d
; HARD-NOT: movem.l {{.*}}, %d
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixdfsi_bits
; HARD-NOT: fmove
; MIR-LABEL: name: volatile_f64_load_align2
; MIR: MOVEM64_LOAD_P
; MIR-SAME: volatile load (s64) from %ir.p, align 2
; MIR-NOT: volatile load
  %value = load volatile double, ptr %p, align 2
  %result = call i32 @llvm.experimental.constrained.fptosi.i32.f64(
      double %value, metadata !"fpexcept.strict")
  ret i32 %result
}

define i32 @volatile_f64_low_word_align2(ptr %p) {
; HARD-LABEL: volatile_f64_low_word_align2:
; HARD: movem.l {{.*}}, %d
; HARD-NOT: movem.l {{.*}}, %d
; MIR-LABEL: name: volatile_f64_low_word_align2
; MIR: MOVEM64_LOAD_P
; MIR-SAME: volatile load (s64) from %ir.p, align 2
; MIR-NOT: volatile load
  %value = load volatile double, ptr %p, align 2
  %bits = bitcast double %value to i64
  %low = trunc i64 %bits to i32
  ret i32 %low
}

define void @volatile_store_align2(float %a, float %b, ptr %p) strictfp {
; HARD-LABEL: volatile_store_align2:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_addsf_raw
; HARD-NOT: move.{{[bw]}}
; HARD-NOT: fmove
; HARD: move.l %{{[da][0-7]}}, {{\(%a[0-7]\)}}
; HARD-NOT: move.l %{{[da][0-7]}}, {{\(%a[0-7]\)}}
; HARD-NOT: fmove
; MIR-LABEL: name: volatile_store_align2
; MIR: volatile store (s32) into %ir.p, align 2
; MIR-NOT: volatile store
  %value = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store volatile float %value, ptr %p, align 2
  ret void
}

define void @volatile_f64_store_align2(double %a, double %b, ptr %p) strictfp {
; HARD-LABEL: volatile_f64_store_align2:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_adddf_raw
; HARD-NOT: fmove
; HARD: movem.l %d{{.*}}, {{.*}}
; HARD-NOT: movem.l %d{{.*}}, {{.*}}
; HARD-NOT: fmove
; MIR-LABEL: name: volatile_f64_store_align2
; MIR: MOVEM64_STORE_P
; MIR-SAME: volatile store (s64) into %ir.p, align 2
; MIR-NOT: volatile store
  %value = call double @llvm.experimental.constrained.fadd.f64(
      double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store volatile double %value, ptr %p, align 2
  ret void
}

define void @volatile_f64_store_identical_words_align2(i32 %word, ptr %p) {
; HARD-LABEL: volatile_f64_store_identical_words_align2:
; HARD: movem.l %d{{.*}}, {{.*}}
; HARD-NOT: movem.l %d{{.*}}, {{.*}}
; MIR-LABEL: name: volatile_f64_store_identical_words_align2
; MIR: MOVEM64_STORE_P
; MIR-SAME: volatile store (s64) into %ir.p, align 2
; MIR-NOT: volatile store
  %wide = zext i32 %word to i64
  %upper = shl i64 %wide, 32
  %same = or i64 %wide, %upper
  %value = bitcast i64 %same to double
  store volatile double %value, ptr %p, align 2
  ret void
}

define i32 @volatile_f64_interleaved_align2(ptr %in, ptr %out) strictfp {
; HARD-LABEL: volatile_f64_interleaved_align2:
; HARD-NOT: fmove
; HARD: movem.l {{.*}}, %d
; HARD-NOT: fmove
; HARD: movem.l %d{{.*}}, {{.*}}
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixdfsi_bits
; HARD-NOT: fmove
; MIR-LABEL: name: volatile_f64_interleaved_align2
; MIR: MOVEM64_LOAD_P
; MIR-SAME: volatile load (s64) from %ir.in, align 2
; MIR: MOVEM64_STORE_P
; MIR-SAME: volatile store (s64) into %ir.out, align 2
; MIR-NOT: volatile load
; MIR-NOT: volatile store
  %value = load volatile double, ptr %in, align 2
  store volatile double %value, ptr %out, align 2
  %result = call i32 @llvm.experimental.constrained.fptosi.i32.f64(
      double %value, metadata !"fpexcept.strict")
  ret i32 %result
}

define void @volatile_f64_load_align1_control(ptr %p) {
; HARD-LABEL: volatile_f64_load_align1_control:
; MIR-LABEL: name: volatile_f64_load_align1_control
; MIR-NOT: MOVEM64
; MIR: volatile load
; MIR-NOT: MOVEM64
  %value = load volatile double, ptr %p, align 1
  ret void
}

define void @volatile_atomic_f64_load_align8_control(ptr %p) {
; HARD-LABEL: volatile_atomic_f64_load_align8_control:
; MIR-LABEL: name: volatile_atomic_f64_load_align8_control
; MIR-NOT: MOVEM64
; MIR: CALLb
; MIR-SAME: @__atomic_load_8
; MIR-NOT: MOVEM64
  %value = load atomic volatile double, ptr %p monotonic, align 8
  ret void
}

define void @volatile_load_store_align2(ptr %in, ptr %out, float %addend) strictfp {
; HARD-LABEL: volatile_load_store_align2:
; HARD-NOT: fmove
; HARD: move.l ({{\%a[0-7]}}), %d{{[0-7]}}
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_addsf_raw
; HARD-NOT: fmove
; HARD: move.l %{{[da][0-7]}}, ({{\%a[0-7]}})
; HARD-NOT: fmove
; MIR-LABEL: name: volatile_load_store_align2
; MIR: volatile load (s32) from %ir.in, align 2
; MIR: volatile store (s32) into %ir.out, align 2
; MIR-NOT: volatile load
; MIR-NOT: volatile store
  %value = load volatile float, ptr %in, align 2
  %sum = call float @llvm.experimental.constrained.fadd.f32(float %value, float %addend, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store volatile float %sum, ptr %out, align 2
  ret void
}

define i32 @volatile_copy_and_convert(ptr %in, ptr %out) strictfp {
; HARD-LABEL: volatile_copy_and_convert:
; HARD-NOT: fmove
; HARD: move.l ({{\%a[0-7]}}), %d{{[0-7]}}
; HARD-NOT: fmove
; HARD: move.l %{{[da][0-7]}}, ({{\%a[0-7]}})
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
; HARD-NOT: fmove
; MIR-LABEL: name: volatile_copy_and_convert
; MIR: volatile load (s32) from %ir.in, align 2
; MIR: volatile store (s32) into %ir.out, align 2
; MIR-NOT: volatile load
; MIR-NOT: volatile store
  %value = load volatile float, ptr %in, align 2
  store volatile float %value, ptr %out, align 2
  %result = call i32 @llvm.experimental.constrained.fptosi.i32.f32(
      float %value, metadata !"fpexcept.strict")
  ret i32 %result
}

define i32 @volatile_atomic_load_align4(ptr %p) strictfp {
; HARD-LABEL: volatile_atomic_load_align4:
; HARD-NOT: fmove
; HARD: move.l {{\(%a[0-7]\)}}, %d{{[0-7]}}
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_fixsfsi_bits
; HARD-NOT: fmove
; MIR-LABEL: name: volatile_atomic_load_align4
; MIR: volatile load monotonic (s32) from %ir.p
; MIR-NOT: volatile load
  %value = load atomic volatile float, ptr %p monotonic, align 4
  %result = call i32 @llvm.experimental.constrained.fptosi.i32.f32(
      float %value, metadata !"fpexcept.strict")
  ret i32 %result
}

define void @volatile_atomic_store_align4(float %a, float %b, ptr %p) strictfp {
; HARD-LABEL: volatile_atomic_store_align4:
; HARD-NOT: fmove
; HARD: jsr __m68k_strict_addsf_raw
; HARD-NOT: fmove
; HARD: move.l %{{[da][0-7]}}, {{\(%a[0-7]\)}}
; HARD-NOT: fmove
; MIR-LABEL: name: volatile_atomic_store_align4
; MIR: volatile store monotonic (s32) into %ir.p
; MIR-NOT: volatile store
  %value = call float @llvm.experimental.constrained.fadd.f32(
      float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store atomic volatile float %value, ptr %p monotonic, align 4
  ret void
}

; IR-LABEL: define i32 @volatile_load_align2
; IR: load volatile float, ptr %p, align 2
; IR: bitcast float
; IR-NOT: load volatile i32
; IR-LABEL: define i32 @volatile_f64_load_align2
; IR: load volatile double, ptr %p, align 2
; IR-NOT: load volatile i64
; IR-LABEL: define i32 @volatile_f64_low_word_align2
; IR: load volatile double, ptr %p, align 2
; IR-NOT: load volatile i64
; IR-LABEL: define void @volatile_store_align2
; IR: store volatile float
; IR-NOT: store volatile i32
; IR-LABEL: define void @volatile_f64_store_align2
; IR: store volatile double
; IR-NOT: store volatile i64
; IR-LABEL: define i32 @volatile_f64_interleaved_align2
; IR: load volatile double, ptr %in, align 2
; IR: store volatile double {{[^,]+}}, ptr %out, align 2
; IR-NOT: load volatile i64
; IR-NOT: store volatile i64
; IR-LABEL: define void @volatile_load_store_align2
; IR: load volatile float, ptr %in, align 2
; IR: store volatile float
; IR-NOT: load volatile i32
; IR-NOT: store volatile i32
; IR-LABEL: define i32 @volatile_copy_and_convert
; IR: load volatile float, ptr %in, align 2
; IR: bitcast float
; IR: call i32 asm sideeffect "", "=d,0"
; IR: bitcast i32
; IR: store volatile float
; IR-NOT: load volatile i32
; IR-NOT: store volatile i32

; O2IR-LABEL: define i32 @volatile_load_align2(
; O2IR: load volatile float, ptr %p, align 2
; O2IR: bitcast float
; O2IR-NOT: load volatile i32
; O0IR-LABEL: define i32 @volatile_f64_load_align2(
; O0IR: load volatile double, ptr %p, align 2
; O0IR-NOT: load volatile i64
; O0IR-LABEL: define i32 @volatile_f64_low_word_align2(
; O0IR: load volatile double, ptr %p, align 2
; O0IR-NOT: load volatile i64
; O0IR-LABEL: define void @volatile_f64_store_align2(
; O0IR: store volatile double
; O0IR-NOT: store volatile i64
; O0IR-LABEL: define void @volatile_f64_store_identical_words_align2(
; O0IR: store volatile double {{[^,]+}}, ptr %p, align 2
; O0IR-NOT: store volatile i64
; O0IR-LABEL: define i32 @volatile_f64_interleaved_align2(
; O0IR: load volatile double, ptr %in, align 2
; O0IR: store volatile double {{[^,]+}}, ptr %out, align 2
; O0IR-NOT: load volatile i64
; O0IR-NOT: store volatile i64
; O2IR-LABEL: define i32 @volatile_f64_load_align2(
; O2IR: load volatile double, ptr %p, align 2
; O2IR-NOT: load volatile i64
; O2IR-LABEL: define i32 @volatile_f64_low_word_align2(
; O2IR: load volatile double, ptr %p, align 2
; O2IR-NOT: load volatile i64
; O2IR-LABEL: define void @volatile_store_align2(
; O2IR: store volatile float
; O2IR-NOT: store volatile i32
; O2IR-LABEL: define void @volatile_f64_store_align2(
; O2IR: store volatile double
; O2IR-NOT: store volatile i64
; O2IR-LABEL: define void @volatile_f64_store_identical_words_align2(
; O2IR: store volatile double {{[^,]+}}, ptr %p, align 2
; O2IR-NOT: store volatile i64
; O2IR-LABEL: define i32 @volatile_f64_interleaved_align2(
; O2IR: load volatile double, ptr %in, align 2
; O2IR: store volatile double {{[^,]+}}, ptr %out, align 2
; O2IR-NOT: load volatile i64
; O2IR-NOT: store volatile i64
; O2IR-LABEL: define void @volatile_load_store_align2(
; O2IR: load volatile float, ptr %in, align 2
; O2IR: bitcast float
; O2IR: store volatile float
; O2IR-NOT: load volatile i32
; O2IR-NOT: store volatile i32
; O2IR-LABEL: define i32 @volatile_copy_and_convert(
; O2IR: load volatile float, ptr %in, align 2
; O2IR: bitcast float
; O2IR: call i32 asm sideeffect "", "=d,0"
; O2IR: bitcast i32
; O2IR: store volatile float
; O2IR-NOT: load volatile i32
; O2IR-NOT: store volatile i32
; O2IR-LABEL: define i32 @volatile_atomic_load_align4(
; O2IR: load atomic volatile float, ptr %p monotonic, align 4
; O2IR: bitcast float
; O2IR-NOT: load atomic volatile i32
; O2IR-LABEL: define void @volatile_atomic_store_align4(
; O2IR: store atomic volatile float
; O2IR-NOT: store atomic volatile i32
