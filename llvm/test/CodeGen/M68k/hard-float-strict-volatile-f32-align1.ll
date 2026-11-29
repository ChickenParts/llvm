; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=ASM
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=ASM
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68060 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=ASM
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68060 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=ASM
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR

declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)

define i32 @copy32(ptr %in, ptr %out) strictfp {
; ASM-LABEL: copy32:
; ASM-NOT: fmove
; ASM: move.l {{.*}}, %d
; ASM-NOT: fmove
; ASM: move.l %{{[da][0-7]}}, {{.*}}
; ASM-NOT: fmove
; ASM: jsr __m68k_strict_fixsfsi_bits
; MIR-LABEL: name: copy32
; MIR: MOV32rp {{.*}}volatile load (s32) from %ir.in, align 1
; MIR-NOT: volatile load
; MIR-NOT: volatile store
; MIR: MOV32pr {{.*}}volatile store (s32) into %ir.out, align 1
; MIR-NOT: volatile load
; MIR-NOT: volatile store
  %v = load volatile float, ptr %in, align 1
  store volatile float %v, ptr %out, align 1
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @copy32_offset(ptr %in, ptr %out) strictfp {
; ASM-LABEL: copy32_offset:
; ASM: move.l (5,%a{{[0-7]}}), %{{[da][0-7]}}
; ASM: move.l %{{[da][0-7]}}, (7,%a{{[0-7]}})
; MIR-LABEL: name: copy32_offset
; MIR: MOV32rp 5, {{.*}}volatile load (s32) from %ir.pi, align 1
; MIR: MOV32pr 7, {{.*}}volatile store (s32) into %ir.po, align 1
  %pi = getelementptr i8, ptr %in, i32 5
  %po = getelementptr i8, ptr %out, i32 7
  %v = load volatile float, ptr %pi, align 1
  store volatile float %v, ptr %po, align 1
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @convert_then_store(ptr %in, ptr %out) strictfp {
; ASM-LABEL: convert_then_store:
; ASM: move.l {{.*}}, %{{[da][0-7]}}
; ASM: jsr __m68k_strict_fixsfsi_bits
; ASM: move.l %{{[da][0-7]}}, {{.*}}
; MIR-LABEL: name: convert_then_store
; MIR: MOV32rp {{.*}}volatile load (s32) from %ir.in, align 1
; MIR-NOT: volatile load
; MIR: CALLb {{.*}}@__m68k_strict_fixsfsi_bits
; MIR: MOV32pr {{.*}}volatile store (s32) into %ir.out, align 1
; MIR-NOT: volatile store
  %v = load volatile float, ptr %in, align 1
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  store volatile float %v, ptr %out, align 1
  ret i32 %r
}

define i32 @load32_bits(ptr %in) {
; ASM-LABEL: load32_bits:
; ASM-NOT: fmove
; ASM: move.l {{.*}}, %d
; ASM-NOT: fmove
; MIR-LABEL: name: load32_bits
; MIR: MOV32rp {{.*}}volatile load (s32) from %ir.in, align 1
; MIR-NOT: volatile load
  %v = load volatile float, ptr %in, align 1
  %bits = bitcast float %v to i32
  ret i32 %bits
}

define void @store32_result(float %a, float %b, ptr %out) strictfp {
; ASM-LABEL: store32_result:
; ASM: jsr __m68k_strict_addsf_raw
; ASM-NOT: fmove
; ASM: move.l %{{[da][0-7]}}, {{.*}}
; MIR-LABEL: name: store32_result
; MIR: MOV32pr {{.*}}volatile store (s32) into %ir.out, align 1
; MIR-NOT: volatile store
  %v = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store volatile float %v, ptr %out, align 1
  ret void
}

define i32 @atomic_align1_control(ptr %in) {
; MIR-LABEL: name: atomic_align1_control
; MIR: CALLb {{.*}}@__atomic_load
; MIR-NOT: volatile load (s32) from %ir.in
  %v = load atomic volatile float, ptr %in monotonic, align 1
  %bits = bitcast float %v to i32
  ret i32 %bits
}

define void @atomic_store_align1_control(ptr %out, i32 %bits) {
; MIR-LABEL: name: atomic_store_align1_control
; MIR: CALLb {{.*}}@__atomic_store
; MIR-NOT: volatile store (s32) into %ir.out
  %v = bitcast i32 %bits to float
  store atomic volatile float %v, ptr %out monotonic, align 1
  ret void
}
