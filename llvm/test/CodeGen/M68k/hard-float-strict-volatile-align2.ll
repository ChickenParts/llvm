; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -print-after=verify < %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=IR
; RUN: opt -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -passes='default<O2>' -S < %s | FileCheck %s --check-prefix=O2IR

declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)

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
; IR-LABEL: define void @volatile_store_align2
; IR: store volatile float
; IR-NOT: store volatile i32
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
; O2IR-LABEL: define void @volatile_store_align2(
; O2IR: store volatile float
; O2IR-NOT: store volatile i32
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
