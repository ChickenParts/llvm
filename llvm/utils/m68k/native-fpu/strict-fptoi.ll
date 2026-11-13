declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i32 @llvm.experimental.constrained.fptoui.i32.f64(double, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptoui.i32.f32(float, metadata)
declare void @clear_fpsr()
declare void @phi_left()
declare void @phi_right()
define i32 @strict_fptosi_computed(i32 %x) strictfp {
  %bits = xor i32 %x, 1
  %value = bitcast i32 %bits to float
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %value, metadata !"fpexcept.strict")
  ret i32 %r
}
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
define i32 @strict_fptoi_graph_loads(i32 %c, ptr %p, ptr %q) noinline optnone strictfp {
  %test = icmp ne i32 %c, 0
  br i1 %test, label %left, label %right
left:
  %a = load float, ptr %p, align 4
  store i32 0, ptr %p, align 4
  call void @phi_left()
  br label %join
right:
  %b = load float, ptr %q, align 4
  call void @phi_right()
  br label %join
join:
  %x = phi float [ %a, %left ], [ %b, %right ]
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_graph_loads_double(i32 %c, ptr %p, ptr %q) noinline optnone strictfp {
  %test = icmp ne i32 %c, 0
  br i1 %test, label %left, label %right
left:
  %a = load double, ptr %p, align 8
  store i64 0, ptr %p, align 8
  call void @phi_left()
  br label %join
right:
  %b = load double, ptr %q, align 8
  call void @phi_right()
  br label %join
join:
  %x = phi double [ %a, %left ], [ %b, %right ]
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_graph_loop(i32 %choose, float %a, float %b) noinline optnone strictfp {
  %test = icmp ne i32 %choose, 0
  br label %loop
loop:
  %i = phi i32 [ 0, %0 ], [ %nexti, %loop ]
  %x = phi float [ %a, %0 ], [ %next, %loop ]
  %next = select i1 %test, float %b, float %x
  call void @phi_left()
  %nexti = add i32 %i, 1
  %again = icmp ult i32 %nexti, 2
  br i1 %again, label %loop, label %exit
exit:
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_observe(float %x, ptr %status) noinline optnone strictfp {
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_mixed_copy(ptr %p, ptr %out, ptr %raw, ptr %status) noinline optnone strictfp {
  %x = load float, ptr %p, align 4
  store float %x, ptr %out, align 4
  %bits = bitcast float %x to i32
  store i32 %bits, ptr %raw, align 4
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_mixed_copy_double(ptr %p, ptr %out, ptr %raw, ptr %status) noinline strictfp {
  %x = load double, ptr %p, align 8
  store double %x, ptr %out, align 8
  %bits = bitcast double %x to i64
  store i64 %bits, ptr %raw, align 8
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_freeze_float(float %x, ptr %status) noinline optnone strictfp {
  %frozen = freeze float %x
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %a = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %frozen, metadata !"fpexcept.strict")
  call void @clear_fpsr()
  %b = call i32 @llvm.experimental.constrained.fptoui.i32.f32(float %frozen, metadata !"fpexcept.strict")
  %sum = add i32 %a, %b
  ret i32 %sum
}
define i32 @strict_fptoi_freeze_double(double %x, ptr %status) noinline optnone strictfp {
  %frozen = freeze double %x
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %a = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %frozen, metadata !"fpexcept.strict")
  call void @clear_fpsr()
  %b = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %frozen, metadata !"fpexcept.strict")
  %sum = add i32 %a, %b
  ret i32 %sum
}
define i32 @strict_fptoi_volatile_copy(ptr %p, ptr %out, ptr %status) noinline optnone strictfp {
  %x = load volatile float, ptr %p, align 4
  store volatile float %x, ptr %out, align 4
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_volatile_loop(ptr %p, i32 %choose) noinline optnone strictfp {
  %a = load volatile float, ptr %p, align 4
  %test = icmp ne i32 %choose, 0
  br label %loop
loop:
  %i = phi i32 [ 0, %0 ], [ %nexti, %loop ]
  %x = phi float [ %a, %0 ], [ %next, %loop ]
  %next = select i1 %test, float %a, float %x
  %nexti = add i32 %i, 1
  %again = icmp ult i32 %nexti, 2
  br i1 %again, label %loop, label %exit
exit:
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @strict_fptoi_atomic_copy(ptr %p, ptr %out, ptr %status) noinline optnone strictfp {
  %x = load atomic float, ptr %p seq_cst, align 4
  store atomic float %x, ptr %out seq_cst, align 4
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
