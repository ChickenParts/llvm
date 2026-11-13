declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i32(i32, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i32(i32, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i32(i32, metadata, metadata)
define void @strict_unsigned_unused(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret void
}
define float @strict_unsigned(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_signed(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret float %r
}
define double @strict_unsigned_double(i32 %x) strictfp {
 %r = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_signed_double(i32 %x) strictfp {
 %r = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret double %r
}
define float @strict_static_signed_nearest(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %x, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_static_unsigned_nearest(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_static_signed_zero(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %x, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_static_unsigned_zero(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_static_signed_up(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %x, metadata !"round.upward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_static_unsigned_up(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.upward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_static_signed_down(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %x, metadata !"round.downward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_static_unsigned_down(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.downward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_static_signed_away(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %x, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_static_unsigned_away(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret float %r
}
define void @strict_static_unsigned_unused(i32 %x) strictfp {
 %r = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.upward", metadata !"fpexcept.strict")
 ret void
}
define void @strict_int_sequence(i32 %a, i32 %b, ptr %after_exact, ptr %after_inexact) noinline optnone strictfp {
  %x = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %y = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %after_exact)
  %z = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %after_inexact)
  ret void
}
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define void @strict_int_raw_signed(i32 %x, ptr %bits, ptr %status) noinline optnone strictfp {
  %f = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %raw = bitcast float %f to i32
  store i32 %raw, ptr %bits
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret void
}
define void @strict_int_raw_unsigned(i32 %x, ptr %bits, ptr %status) noinline optnone strictfp {
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %raw = bitcast float %f to i32
  store i32 %raw, ptr %bits
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret void
}
define float @strict_int_raw_return_up(i32 %x, ptr %converted, ptr %status) noinline optnone strictfp {
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.upward", metadata !"fpexcept.strict")
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted
  ret float %f
}
define i32 @strict_int_raw_phi(i32 %pick, i32 %x, ptr %bits, ptr %status) noinline optnone strictfp {
entry:
  %c = icmp ne i32 %pick, 0
  br i1 %c, label %up, label %down
up:
  %u = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.upward", metadata !"fpexcept.strict")
  br label %join
down:
  %d = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %x, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
join:
  %f = phi float [ %u, %up ], [ %d, %down ]
  %raw = bitcast float %f to i32
  store i32 %raw, ptr %bits
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %i
}
