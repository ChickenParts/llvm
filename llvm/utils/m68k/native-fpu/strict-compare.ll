target triple = "m68k-unknown-linux-gnu"
declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare i1 @llvm.experimental.constrained.fcmps.f64(double, double, metadata, metadata)
declare i1 @llvm.experimental.constrained.fcmp.f32(float, float, metadata, metadata)
declare i1 @llvm.experimental.constrained.fcmps.f32(float, float, metadata, metadata)

define i32 @quiet_less(double %a, double %b) strictfp {
  %cmp = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
  %result = zext i1 %cmp to i32
  ret i32 %result
}

define i32 @signaling_less(double %a, double %b) strictfp {
  %cmp = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
  %result = zext i1 %cmp to i32
  ret i32 %result
}

define i32 @quiet_equal(double %a, double %b) strictfp {
  %cmp = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"oeq", metadata !"fpexcept.strict")
  %result = zext i1 %cmp to i32
  ret i32 %result
}

define i32 @quiet_unordered(float %a, float %b) strictfp {
  %cmp = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"uno", metadata !"fpexcept.strict")
  %result = zext i1 %cmp to i32
  ret i32 %result
}

define i32 @signaling_unordered(float %a, float %b) strictfp {
  %cmp = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"uno", metadata !"fpexcept.strict")
  %result = zext i1 %cmp to i32
  ret i32 %result
}
