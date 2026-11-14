declare float @llvm.experimental.constrained.fptrunc.f32.f64(double, metadata, metadata)
define float @narrow_dynamic(double %x) strictfp {
  %r = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
define float @narrow_nearest(double %x) strictfp {
  %r = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.tonearest", metadata !"fpexcept.strict")
  ret float %r
}
define float @narrow_zero(double %x) strictfp {
  %r = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.towardzero", metadata !"fpexcept.strict")
  ret float %r
}
define float @narrow_down(double %x) strictfp {
  %r = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.downward", metadata !"fpexcept.strict")
  ret float %r
}
define float @narrow_up(double %x) strictfp {
  %r = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.upward", metadata !"fpexcept.strict")
  ret float %r
}
define float @narrow_away(double %x) strictfp {
  %r = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  ret float %r
}
define float @narrow_loaded_observe(ptr %p, ptr %before) noinline optnone strictfp {
  %x = load double, ptr %p, align 4
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %before)
  %r = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
define void @narrow_unused_snan(double %x) noinline optnone strictfp {
  %r = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}
