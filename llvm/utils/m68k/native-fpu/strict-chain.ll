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
