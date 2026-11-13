declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i32 @llvm.experimental.constrained.fptoui.i32.f64(double, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptoui.i32.f32(float, metadata)
declare void @clear_fpsr()
declare void @phi_left()
declare void @phi_right()
define i32 @strict_fptosi(double %x) strictfp {
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoui(double %x) strictfp {
  %r = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define void @strict_fptosi_unused(double %x) strictfp {
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret void
}
define i32 @strict_fptosi_loaded(ptr %p) strictfp {
  %x = load double, ptr %p, align 8
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoui_loaded(ptr %p) strictfp {
  %x = load double, ptr %p, align 8
  %r = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptosi_float(float %x) strictfp {
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoui_float(float %x) strictfp {
  %r = call i32 @llvm.experimental.constrained.fptoui.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptosi_float_loaded(ptr %p) strictfp {
  %x = load float, ptr %p, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoui_float_loaded(ptr %p) strictfp {
  %x = load float, ptr %p, align 4
  %r = call i32 @llvm.experimental.constrained.fptoui.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptosi_float_store(ptr %p) strictfp {
  %x = load float, ptr %p, align 4
  store i32 0, ptr %p, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_float_multi(float %x) strictfp {
  %a = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  call void @clear_fpsr()
  %b = call i32 @llvm.experimental.constrained.fptoui.i32.f32(float %x, metadata !"fpexcept.strict")
  %sum = add i32 %a, %b
  ret i32 %sum
}
define i32 @strict_fptoi_double_multi(double %x) strictfp {
  %a = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  call void @clear_fpsr()
  %b = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %x, metadata !"fpexcept.strict")
  %sum = add i32 %a, %b
  ret i32 %sum
}
define i32 @strict_fptoi_float_multi_load(ptr %p) strictfp {
  %x = load float, ptr %p, align 4
  %a = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  store i32 0, ptr %p, align 4
  call void @clear_fpsr()
  %b = call i32 @llvm.experimental.constrained.fptoui.i32.f32(float %x, metadata !"fpexcept.strict")
  %sum = add i32 %a, %b
  ret i32 %sum
}
define i32 @strict_fptoi_float_select(i32 %c, float %a, float %b) strictfp {
  %test = icmp ne i32 %c, 0
  %x = select i1 %test, float %a, float %b
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_double_select(i32 %c, double %a, double %b) strictfp {
  %test = icmp ne i32 %c, 0
  %x = select i1 %test, double %a, double %b
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_float_phi(i32 %c, float %a, float %b) strictfp {
  %test = icmp ne i32 %c, 0
  br i1 %test, label %left, label %right
left:
  call void @phi_left()
  br label %join
right:
  call void @phi_right()
  br label %join
join:
  %x = phi float [ %a, %left ], [ %b, %right ]
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_double_phi(i32 %c, double %a, double %b) strictfp {
  %test = icmp ne i32 %c, 0
  br i1 %test, label %left, label %right
left:
  call void @phi_left()
  br label %join
right:
  call void @phi_right()
  br label %join
join:
  %x = phi double [ %a, %left ], [ %b, %right ]
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @raw_float_bits_before_store(ptr %p) {
  %x = load float, ptr %p, align 4
  store i32 0, ptr %p, align 4
  %bits = bitcast float %x to i32
  ret i32 %bits
}
