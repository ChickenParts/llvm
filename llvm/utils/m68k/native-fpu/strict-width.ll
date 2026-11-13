declare double @llvm.experimental.constrained.fpext.f64.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare void @width_clear_fpsr()
define double @strict_fpext(float %x) strictfp {
  %r = call double @llvm.experimental.constrained.fpext.f64.f32(float %x, metadata !"fpexcept.strict")
  ret double %r
}
define double @strict_fpext_loaded(ptr %p) noinline optnone strictfp {
  %x = load float, ptr %p, align 4
  %r = call double @llvm.experimental.constrained.fpext.f64.f32(float %x, metadata !"fpexcept.strict")
  ret double %r
}
define void @strict_fpext_unused(float %x) strictfp {
  %r = call double @llvm.experimental.constrained.fpext.f64.f32(float %x, metadata !"fpexcept.strict")
  ret void
}
define void @strict_fpext_then_fptosi(float %x) noinline optnone strictfp {
  %a = call double @llvm.experimental.constrained.fpext.f64.f32(float %x, metadata !"fpexcept.strict")
  call void @width_clear_fpsr()
  %b = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret void
}
