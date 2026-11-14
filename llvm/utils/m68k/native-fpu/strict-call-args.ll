target triple = "m68k-unknown-linux-gnu"
declare i32 @observe_call32(float, float)
declare i32 @observe_call64(double, double)
declare i32 @observe_call_varargs(i32, ...)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)

define i32 @raw_int_call32(i32 %a) strictfp {
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %seen = notail call i32 @observe_call32(float %f, float %f)
  ret i32 %seen
}

define i32 @raw_roundtrip_call32(i32 %a, i32 %other, i32 %pick) strictfp {
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %a, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %i = bitcast float %f to i32
  %g = bitcast i32 %i to float
  %alt = bitcast i32 %other to float
  %c = icmp ne i32 %pick, 0
  %s = select i1 %c, float %g, float %alt
  %seen = notail call i32 @observe_call32(float %s, float %alt)
  ret i32 %seen
}

define i32 @raw_call32(i32 %a, i32 %b, i32 %pick) strictfp {
  %x = bitcast i32 %a to float
  %y = bitcast i32 %b to float
  %c = icmp ne i32 %pick, 0
  %s = select i1 %c, float %x, float %y
  %seen = notail call i32 @observe_call32(float %s, float %x)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %s, metadata !"fpexcept.strict")
  ret i32 %seen
}

define i32 @raw_indirect_call32(i32 %a, i32 %b, i32 %pick, ptr %fn) strictfp {
  %x = bitcast i32 %a to float
  %y = bitcast i32 %b to float
  %c = icmp ne i32 %pick, 0
  %s = select i1 %c, float %x, float %y
  %seen = notail call i32 %fn(float %s, float %x)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %s, metadata !"fpexcept.strict")
  ret i32 %seen
}

define i32 @raw_call64(ptr %a, ptr %b, i32 %pick) strictfp {
  %x = load double, ptr %a, align 4
  %y = load double, ptr %b, align 4
  %c = icmp ne i32 %pick, 0
  %s = select i1 %c, double %x, double %y
  %seen = notail call i32 @observe_call64(double %s, double %x)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %s, metadata !"fpexcept.strict")
  ret i32 %seen
}

define double @result_call_return64(i32 %ah, i32 %al, i32 %bh, i32 %bl) strictfp {
  %az = zext i32 %ah to i64
  %as = shl i64 %az, 32
  %alz = zext i32 %al to i64
  %ai = or i64 %as, %alz
  %a = bitcast i64 %ai to double
  %bz = zext i32 %bh to i64
  %bs = shl i64 %bz, 32
  %blz = zext i32 %bl to i64
  %bi = or i64 %bs, %blz
  %b = bitcast i64 %bi to double
  %r = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %seen = notail call i32 (i32, ...) @observe_call_varargs(i32 2, double %r, double %a)
  ret double %r
}
