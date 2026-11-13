declare float @llvm.experimental.constrained.fmul.f32(float, float, metadata, metadata)
define float @strict_f32_fmul_dynamic(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fmul.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fmul_nearest(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fmul.f32(float %a, float %b, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fmul_zero(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fmul.f32(float %a, float %b, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fmul_down(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fmul.f32(float %a, float %b, metadata !"round.downward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fmul_up(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fmul.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fmul_away(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fmul.f32(float %a, float %b, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret float %r
}
declare float @llvm.experimental.constrained.fdiv.f32(float, float, metadata, metadata)
define float @strict_f32_fdiv_dynamic(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fdiv.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fdiv_nearest(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fdiv.f32(float %a, float %b, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fdiv_zero(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fdiv.f32(float %a, float %b, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fdiv_down(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fdiv.f32(float %a, float %b, metadata !"round.downward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fdiv_up(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fdiv.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fdiv_away(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fdiv.f32(float %a, float %b, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret float %r
}
declare double @llvm.experimental.constrained.fmul.f64(double, double, metadata, metadata)
define double @strict_f64_fmul_dynamic(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fmul.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fmul_nearest(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fmul.f64(double %a, double %b, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fmul_zero(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fmul.f64(double %a, double %b, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fmul_down(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fmul.f64(double %a, double %b, metadata !"round.downward", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fmul_up(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fmul.f64(double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fmul_away(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fmul.f64(double %a, double %b, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret double %r
}
declare double @llvm.experimental.constrained.fdiv.f64(double, double, metadata, metadata)
define double @strict_f64_fdiv_dynamic(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fdiv.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fdiv_nearest(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fdiv.f64(double %a, double %b, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fdiv_zero(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fdiv.f64(double %a, double %b, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fdiv_down(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fdiv.f64(double %a, double %b, metadata !"round.downward", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fdiv_up(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fdiv.f64(double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fdiv_away(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fdiv.f64(double %a, double %b, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret double %r
}
define void @strict_muldiv_observe(double %a, double %b, ptr %before) noinline optnone strictfp {
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %before)
  %r = call double @llvm.experimental.constrained.fmul.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}
