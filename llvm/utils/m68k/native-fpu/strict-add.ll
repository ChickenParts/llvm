declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
define float @strict_f32_fadd_dynamic(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fadd_nearest(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fadd_zero(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fadd_down(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.downward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fadd_up(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fadd_away(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret float %r
}
declare float @llvm.experimental.constrained.fsub.f32(float, float, metadata, metadata)
define float @strict_f32_fsub_dynamic(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fsub.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fsub_nearest(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fsub.f32(float %a, float %b, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fsub_zero(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fsub.f32(float %a, float %b, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fsub_down(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fsub.f32(float %a, float %b, metadata !"round.downward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fsub_up(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fsub.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
 ret float %r
}
define float @strict_f32_fsub_away(float %a, float %b) strictfp {
 %r = call float @llvm.experimental.constrained.fsub.f32(float %a, float %b, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret float %r
}
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
define double @strict_f64_fadd_dynamic(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fadd_nearest(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fadd_zero(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fadd_down(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.downward", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fadd_up(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fadd_away(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret double %r
}
declare double @llvm.experimental.constrained.fsub.f64(double, double, metadata, metadata)
define double @strict_f64_fsub_dynamic(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fsub.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fsub_nearest(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fsub.f64(double %a, double %b, metadata !"round.tonearest", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fsub_zero(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fsub.f64(double %a, double %b, metadata !"round.towardzero", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fsub_down(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fsub.f64(double %a, double %b, metadata !"round.downward", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fsub_up(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fsub.f64(double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
 ret double %r
}
define double @strict_f64_fsub_away(double %a, double %b) strictfp {
 %r = call double @llvm.experimental.constrained.fsub.f64(double %a, double %b, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
 ret double %r
}
define void @strict_add_observe(double %a, double %b, ptr %before) noinline optnone strictfp {
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %before)
  %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}
