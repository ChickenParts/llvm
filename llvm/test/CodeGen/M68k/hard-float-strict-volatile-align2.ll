; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=HARD
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR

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
