; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
; Strict f32 operations entered from the synthetic supervisor ROM.
target triple = "m68k-unknown-linux-gnu"
declare float @llvm.experimental.constrained.fmul.f32(float, float, metadata, metadata)
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare float @llvm.experimental.constrained.sqrt.f32(float, metadata, metadata)
declare float @llvm.experimental.constrained.fdiv.f32(float, float, metadata, metadata)
define void @strict_sqrt_probe(i32 %x, ptr %out) strictfp {
  %f = bitcast i32 %x to float
  %r = call float @llvm.experimental.constrained.sqrt.f32(float %f, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %b = bitcast float %r to i32
  store volatile i32 %b, ptr %out
  ret void
}
define void @strict_div_probe(i32 %x, i32 %y, ptr %out) strictfp {
  %a = bitcast i32 %x to float
  %b = bitcast i32 %y to float
  %r = call float @llvm.experimental.constrained.fdiv.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %z = bitcast float %r to i32
  store volatile i32 %z, ptr %out
  ret void
}
define void @strict_mul_probe(i32 %x, i32 %y, ptr %out) strictfp {
  %a = bitcast i32 %x to float
  %b = bitcast i32 %y to float
  %r = call float @llvm.experimental.constrained.fmul.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  store volatile i32 %bits, ptr %out
  ret void
}
define void @strict_snan(i32 %x, i32 %y, ptr %out) strictfp {
  %a = bitcast i32 %x to float
  %b = bitcast i32 %y to float
  %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  store volatile i32 %bits, ptr %out
  ret void
}
