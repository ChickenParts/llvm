declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.fadd.f64(double, double, metadata, metadata)
define void @copy32(i32 %a, i32 %b, ptr %out, ptr %status) noinline optnone strictfp {
 %x = bitcast i32 %a to float
 %y = bitcast i32 %b to float
 %r = call float @llvm.experimental.constrained.fadd.f32(float %x, float %y, metadata !"round.dynamic", metadata !"fpexcept.strict")
 %bits = bitcast float %r to i32
 store i32 %bits, ptr %out
 call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
 ret void
}
define void @copy64(ptr %a, ptr %b, ptr %out, ptr %status) noinline optnone strictfp {
 %x = load double, ptr %a, align 4
 %y = load double, ptr %b, align 4
 %r = call double @llvm.experimental.constrained.fadd.f64(double %x, double %y, metadata !"round.dynamic", metadata !"fpexcept.strict")
 store double %r, ptr %out, align 4
 call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
 ret void
}
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @copy_leaf(i32 %c, float %a, float %b) strictfp {
 %ai = bitcast float %a to i32
 %bi = bitcast float %b to i32
 %as = bitcast i32 %ai to float
 %bs = bitcast i32 %bi to float
 %test = icmp ne i32 %c, 0
 %x = select i1 %test, float %as, float %bs
 %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
 ret i32 %r
}
