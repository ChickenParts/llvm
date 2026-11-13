declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i1 @llvm.experimental.constrained.fcmp.f32(float, float, metadata, metadata)

define i32 @chain_nan(float %a, float %b, ptr %before, ptr %between, ptr %after) noinline optnone strictfp {
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %before)
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %between)
  call void asm sideeffect "fmovel $0,fps", "d,~{memory}"(i32 0)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %after)
  ret i32 %r
}

define i32 @chain_round(float %a, float %b, ptr %bits, ptr %between) noinline optnone strictfp {
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %raw = bitcast float %x to i32
  store i32 %raw, ptr %bits
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %between)
  %c = call i1 @llvm.experimental.constrained.fcmp.f32(float %x, float 1.000000e+00, metadata !"ogt", metadata !"fpexcept.strict")
  %r = zext i1 %c to i32
  ret i32 %r
}
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
declare double @llvm.experimental.constrained.sqrt.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.sqrt.f32(float, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare double @llvm.experimental.constrained.fpext.f64.f32(float, metadata)
declare float @llvm.experimental.constrained.fptrunc.f32.f64(double, metadata, metadata)
declare float @llvm.experimental.constrained.fmul.f32(float, float, metadata, metadata)
declare float @llvm.experimental.constrained.fdiv.f32(float, float, metadata, metadata)

define i32 @chain_double_test(double %a, double %b, ptr %mid) noinline optnone strictfp {
  %x = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %mid)
  %y = call double @llvm.experimental.constrained.sqrt.f64(double %x, metadata !"round.downward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %y, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @chain_width_test(float %a, ptr %mid) noinline optnone strictfp {
  %x = call double @llvm.experimental.constrained.fpext.f64.f32(float %a, metadata !"fpexcept.strict")
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %mid)
  call void asm sideeffect "fmovel $0,fps", "d,~{memory}"(i32 0)
  %y = call float @llvm.experimental.constrained.fptrunc.f32.f64(double %x, metadata !"round.upward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %y, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @chain_muldiv_test(float %a, float %b) noinline optnone strictfp {
  %x = call float @llvm.experimental.constrained.fmul.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %y = call float @llvm.experimental.constrained.fdiv.f32(float %x, float %b, metadata !"round.downward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %y, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @chain_sqrt_test(float %a) noinline optnone strictfp {
  %x = call float @llvm.experimental.constrained.sqrt.f32(float %a, metadata !"round.upward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
declare double @llvm.experimental.constrained.fmul.f64(double, double, metadata, metadata)
declare double @llvm.experimental.constrained.fdiv.f64(double, double, metadata, metadata)
define i32 @chain_double_muldiv_test(double %a, double %b) noinline optnone strictfp {
  %x = call double @llvm.experimental.constrained.fmul.f64(double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %y = call double @llvm.experimental.constrained.fdiv.f64(double %x, double %b, metadata !"round.downward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %y, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @chain_branch_test(i32 %pick, float %nan, float %normal, ptr %mid) noinline optnone strictfp {
entry:
  %which = icmp ne i32 %pick, 0
  br i1 %which, label %left, label %right
left:
  %x = call float @llvm.experimental.constrained.fadd.f32(float %nan, float 1.000000e+00, metadata !"round.dynamic", metadata !"fpexcept.strict")
  br label %join
right:
  %y = call float @llvm.experimental.constrained.fadd.f32(float %normal, float 1.000000e+00, metadata !"round.dynamic", metadata !"fpexcept.strict")
  br label %join
join:
  %z = phi float [ %x, %left ], [ %y, %right ]
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %mid)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %z, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @chain_loop_test(float %a, i32 %n) noinline optnone strictfp {
entry:
  br label %loop
loop:
  %x = phi float [ %a, %entry ], [ %next, %loop ]
  %i = phi i32 [ 0, %entry ], [ %inc, %loop ]
  %next = call float @llvm.experimental.constrained.fadd.f32(float %x, float 1.000000e+00, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %next, metadata !"fpexcept.strict")
  %inc = add i32 %i, 1
  %more = icmp slt i32 %inc, %n
  br i1 %more, label %loop, label %exit
exit:
  ret i32 %r
}
define float @chain_escape_float(float %a, float %b, ptr %out) noinline optnone strictfp {
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  store i32 %r, ptr %out
  ret float %x
}
define double @chain_escape_double(double %a, double %b, ptr %out) noinline optnone strictfp {
  %x = call double @llvm.experimental.constrained.fadd.f64(double %a, double %b, metadata !"round.upward", metadata !"fpexcept.strict")
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  store i32 %r, ptr %out
  ret double %x
}
define float @chain_return_phi(i32 %pick, float %a, float %b, ptr %out) noinline optnone strictfp {
entry:
  %which = icmp ne i32 %pick, 0
  br i1 %which, label %left, label %right
left:
  %x = call float @llvm.experimental.constrained.fadd.f32(float %a, float 1.000000e+00, metadata !"round.dynamic", metadata !"fpexcept.strict")
  br label %join
right:
  %y = call float @llvm.experimental.constrained.sqrt.f32(float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  br label %join
join:
  %z = phi float [ %x, %left ], [ %y, %right ]
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %z, metadata !"fpexcept.strict")
  store i32 %r, ptr %out
  ret float %z
}
