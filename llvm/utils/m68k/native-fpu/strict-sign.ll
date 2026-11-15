target triple = "m68k-unknown-linux-gnu"
declare double @llvm.experimental.constrained.fpext.f64.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
declare float @llvm.fabs.f32(float)
declare float @llvm.copysign.f32(float, float)
declare void @sign_take32(float)
define void @sign_neg32(ptr %magnitude, ptr %sign, ptr %out, ptr %before, ptr %after) strictfp {
  %v = load float, ptr %magnitude, align 4
  %r = fneg float %v
  %bits = bitcast float %r to i32
  store i32 %bits, ptr %out, align 4
  call void @sign_take32(float %r)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %r, metadata !"fpexcept.strict")
  %end = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %end, ptr %after, align 4
  ret void
}
define void @sign_abs32(ptr %magnitude, ptr %sign, ptr %out, ptr %before, ptr %after) strictfp {
  %v = load float, ptr %magnitude, align 4
  %r = call float @llvm.fabs.f32(float %v)
  %bits = bitcast float %r to i32
  store i32 %bits, ptr %out, align 4
  call void @sign_take32(float %r)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %r, metadata !"fpexcept.strict")
  %end = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %end, ptr %after, align 4
  ret void
}
define void @sign_copy32(ptr %magnitude, ptr %sign, ptr %out, ptr %before, ptr %after) strictfp {
  %v = load float, ptr %magnitude, align 4
  %s = load float, ptr %sign, align 4
  %r = call float @llvm.copysign.f32(float %v, float %s)
  %bits = bitcast float %r to i32
  store i32 %bits, ptr %out, align 4
  call void @sign_take32(float %r)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %r, metadata !"fpexcept.strict")
  %end = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %end, ptr %after, align 4
  ret void
}
define float @sign_quiet_return32(i32 %value, ptr %sign) strictfp {
  %f = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %s = load float, ptr %sign, align 4
  %r = call float @llvm.copysign.f32(float %f, float %s)
  ret float %r
}
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i32(i32, metadata, metadata)
declare double @llvm.fabs.f64(double)
declare double @llvm.copysign.f64(double, double)
declare void @sign_take64(double)
define void @sign_neg64(ptr %magnitude, ptr %sign, ptr %out, ptr %before, ptr %after) strictfp {
  %v = load double, ptr %magnitude, align 4
  %r = fneg double %v
  %bits = bitcast double %r to i64
  store i64 %bits, ptr %out, align 4
  call void @sign_take64(double %r)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %r, metadata !"fpexcept.strict")
  %end = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %end, ptr %after, align 4
  ret void
}
define void @sign_abs64(ptr %magnitude, ptr %sign, ptr %out, ptr %before, ptr %after) strictfp {
  %v = load double, ptr %magnitude, align 4
  %r = call double @llvm.fabs.f64(double %v)
  %bits = bitcast double %r to i64
  store i64 %bits, ptr %out, align 4
  call void @sign_take64(double %r)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %r, metadata !"fpexcept.strict")
  %end = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %end, ptr %after, align 4
  ret void
}
define void @sign_copy64(ptr %magnitude, ptr %sign, ptr %out, ptr %before, ptr %after) strictfp {
  %v = load double, ptr %magnitude, align 4
  %s = load double, ptr %sign, align 4
  %r = call double @llvm.copysign.f64(double %v, double %s)
  %bits = bitcast double %r to i64
  store i64 %bits, ptr %out, align 4
  call void @sign_take64(double %r)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %r, metadata !"fpexcept.strict")
  %end = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %end, ptr %after, align 4
  ret void
}
define double @sign_quiet_return64(i32 %value, ptr %sign) strictfp {
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %s = load double, ptr %sign, align 4
  %r = call double @llvm.copysign.f64(double %f, double %s)
  ret double %r
}
define void @sign_loop32(ptr %input, ptr %out) strictfp {
entry:
  br label %loop
loop:
  %i = phi i32 [0, %entry], [%next, %loop]
  %p = getelementptr float, ptr %input, i32 %i
  %v = load float, ptr %p, align 4
  %n = fneg float %v
  %bits = bitcast float %n to i32
  %dest = getelementptr i32, ptr %out, i32 %i
  store i32 %bits, ptr %dest, align 4
  %unused = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %n, metadata !"fpexcept.strict")
  %next = add i32 %i, 1
  %done = icmp eq i32 %next, 3
  br i1 %done, label %exit, label %loop
exit:
  ret void
}
define void @sign_phi64(i32 %choose, ptr %magnitude, ptr %sign, ptr %out, ptr %before) strictfp {
  %v = load double, ptr %magnitude, align 4
  %s = load double, ptr %sign, align 4
  %condition = icmp ne i32 %choose, 0
  br i1 %condition, label %copy, label %absolute
copy:
  %c = call double @llvm.copysign.f64(double %v, double %s)
  br label %join
absolute:
  %a = call double @llvm.fabs.f64(double %v)
  br label %join
join:
  %r = phi double [%c, %copy], [%a, %absolute]
  %bits = bitcast double %r to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %unused = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %r, metadata !"fpexcept.strict")
  ret void
}

define double @sign_quiet_nan64(ptr %magnitude, ptr %sign) strictfp {
  %v = load float, ptr %magnitude, align 4
  %q = call double @llvm.experimental.constrained.fpext.f64.f32(float %v, metadata !"fpexcept.strict")
  %s = load double, ptr %sign, align 4
  %r = call double @llvm.copysign.f64(double %q, double %s)
  ret double %r
}
