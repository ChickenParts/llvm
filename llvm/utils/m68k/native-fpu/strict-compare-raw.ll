declare i1 @llvm.experimental.constrained.fcmp.f32(float, float, metadata, metadata)
declare i1 @llvm.experimental.constrained.fcmps.f32(float, float, metadata, metadata)
declare i1 @llvm.experimental.constrained.fcmp.f64(double, double, metadata, metadata)
declare i1 @llvm.experimental.constrained.fcmps.f64(double, double, metadata, metadata)
define i32 @raw_f32_fcmp_1(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"oeq", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_2(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"ogt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_3(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"oge", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_4(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"olt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_5(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"ole", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_6(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"one", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_7(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"ord", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_8(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"uno", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_9(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"ueq", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_10(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"ugt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_11(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"uge", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_12(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"ult", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_13(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"ule", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmp_14(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f32(float %a, float %b, metadata !"une", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_1(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"oeq", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_2(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"ogt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_3(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"oge", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_4(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"olt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_5(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"ole", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_6(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"one", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_7(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"ord", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_8(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"uno", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_9(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"ueq", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_10(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"ugt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_11(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"uge", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_12(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"ult", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_13(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"ule", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f32_fcmps_14(float %a, float %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f32(float %a, float %b, metadata !"une", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_1(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"oeq", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_2(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"ogt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_3(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"oge", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_4(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_5(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"ole", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_6(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"one", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_7(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"ord", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_8(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"uno", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_9(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"ueq", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_10(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"ugt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_11(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"uge", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_12(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"ult", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_13(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"ule", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmp_14(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"une", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_1(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"oeq", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_2(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"ogt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_3(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"oge", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_4(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"olt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_5(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"ole", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_6(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"one", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_7(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"ord", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_8(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"uno", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_9(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"ueq", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_10(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"ugt", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_11(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"uge", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_12(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"ult", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_13(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"ule", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_f64_fcmps_14(double %a, double %b) strictfp {
 %r = call i1 @llvm.experimental.constrained.fcmps.f64(double %a, double %b, metadata !"une", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
define i32 @raw_observe(double %a, double %b, ptr %status) noinline optnone strictfp {
 call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"uno", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
define i32 @raw_shared(double %a, double %b, ptr %between) noinline optnone strictfp {
 %x = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %a, metadata !"fpexcept.strict")
 call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %between)
 call void asm sideeffect "fmovel $0,fps", "d,~{memory}"(i32 0)
 %r = call i1 @llvm.experimental.constrained.fcmp.f64(double %a, double %b, metadata !"uno", metadata !"fpexcept.strict")
 %z = zext i1 %r to i32
 ret i32 %z
}
