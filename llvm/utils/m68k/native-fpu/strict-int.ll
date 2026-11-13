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
