declare float @llvm.experimental.constrained.sqrt.f32(float, metadata, metadata)
define float @strict_f32_sqrt_dynamic(float %a) strictfp {
 %r = call float @llvm.experimental.constrained.sqrt.f32(float %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_sqrt_nearest(float %a) strictfp {
 %r = call float @llvm.experimental.constrained.sqrt.f32(float %a, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_sqrt_zero(float %a) strictfp {
 %r = call float @llvm.experimental.constrained.sqrt.f32(float %a, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_sqrt_down(float %a) strictfp {
 %r = call float @llvm.experimental.constrained.sqrt.f32(float %a, metadata !"round.downward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_sqrt_up(float %a) strictfp {
 %r = call float @llvm.experimental.constrained.sqrt.f32(float %a, metadata !"round.upward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_sqrt_away(float %a) strictfp {
 %r = call float @llvm.experimental.constrained.sqrt.f32(float %a, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret float %r
}
declare double @llvm.experimental.constrained.sqrt.f64(double, metadata, metadata)
define double @strict_f64_sqrt_dynamic(double %a) strictfp {
 %r = call double @llvm.experimental.constrained.sqrt.f64(double %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_sqrt_nearest(double %a) strictfp {
 %r = call double @llvm.experimental.constrained.sqrt.f64(double %a, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_sqrt_zero(double %a) strictfp {
 %r = call double @llvm.experimental.constrained.sqrt.f64(double %a, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_sqrt_down(double %a) strictfp {
 %r = call double @llvm.experimental.constrained.sqrt.f64(double %a, metadata !"round.downward", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_sqrt_up(double %a) strictfp {
 %r = call double @llvm.experimental.constrained.sqrt.f64(double %a, metadata !"round.upward", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_sqrt_away(double %a) strictfp {
 %r = call double @llvm.experimental.constrained.sqrt.f64(double %a, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret double %r
}
define void @strict_sqrt_observe(double %a, ptr %before) noinline optnone strictfp {
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %before)
  %r = call double @llvm.experimental.constrained.sqrt.f64(double %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}
