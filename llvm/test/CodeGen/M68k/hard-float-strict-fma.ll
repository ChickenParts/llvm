; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s

declare float @llvm.experimental.constrained.fma.f32(float, float, float, metadata, metadata)

define i32 @fma_sf_bits(float %a, float %b, float %c) strictfp {
; CHECK-LABEL: fma_sf_bits:
; CHECK-NOT: fmove
; CHECK: jsr {{.*}}__m68k_strict_fmasf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
  %r = call float @llvm.experimental.constrained.fma.f32(float %a, float %b, float %c, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

define void @fma_sf_store(float %a, float %b, float %c, ptr %out) strictfp {
; CHECK-LABEL: fma_sf_store:
; CHECK: jsr {{.*}}__m68k_strict_fmasf_raw
; CHECK-NOT: fmove
; CHECK: rts
  %r = call float @llvm.experimental.constrained.fma.f32(float %a, float %b, float %c, metadata !"round.dynamic", metadata !"fpexcept.strict")
  store float %r, ptr %out, align 4
  ret void
}

define float @fma_sf_return(float %a, float %b, float %c) strictfp {
; CHECK-LABEL: fma_sf_return:
; CHECK: jsr {{.*}}__m68k_strict_fmasf_raw
; CHECK: jsr {{.*}}__m68k_strict_rawsf_to_fp
; CHECK-NOT: fmove
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
  %r = call float @llvm.experimental.constrained.fma.f32(float %a, float %b, float %c, metadata !"round.downward", metadata !"fpexcept.strict")
  ret float %r
}

define void @fma_sf_unused(float %a, float %b, float %c) strictfp {
; CHECK-LABEL: fma_sf_unused:
; CHECK: jsr {{.*}}__m68k_strict_fmasf_raw
; CHECK-NOT: __m68k_strict_rawsf_to_fp
; CHECK: rts
  %unused = call float @llvm.experimental.constrained.fma.f32(float %a, float %b, float %c, metadata !"round.towardzero", metadata !"fpexcept.strict")
  ret void
}

define i32 @fma_sf_upward(float %a, float %b, float %c) strictfp {
; CHECK-LABEL: fma_sf_upward:
; CHECK: jsr {{.*}}__m68k_strict_fmasf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
  %r = call float @llvm.experimental.constrained.fma.f32(float %a, float %b, float %c, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

define i32 @fma_sf_nearest_away(float %a, float %b, float %c) strictfp {
; CHECK-LABEL: fma_sf_nearest_away:
; CHECK: jsr {{.*}}__m68k_strict_fmasf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
  %r = call float @llvm.experimental.constrained.fma.f32(float %a, float %b, float %c, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

define i32 @fma_sf_chain(float %a, float %b, float %c, float %d) strictfp {
; CHECK-LABEL: fma_sf_chain:
; CHECK-COUNT-2: jsr {{.*}}__m68k_strict_fmasf_raw
; CHECK-NOT: fmove
; CHECK-NOT: fmul
; CHECK-NOT: fadd
; CHECK: rts
  %first = call float @llvm.experimental.constrained.fma.f32(float %a, float %b, float %c, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %second = call float @llvm.experimental.constrained.fma.f32(float %first, float %d, float %c, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %second to i32
  ret i32 %bits
}
