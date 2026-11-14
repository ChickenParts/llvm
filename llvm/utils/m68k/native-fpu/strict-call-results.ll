target triple = "m68k-unknown-linux-gnu"
declare float @call_produce_sf(ptr, i32)
declare double @call_produce_df(ptr, i32)
declare void @call_clobber_fp0(i32, i32)
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)

define i32 @use_result_sf(ptr %image, i32 %flags, ptr %out, ptr %before, i32 %control) strictfp {
  %v = call float @call_produce_sf(ptr %image, i32 %flags)
  call void asm sideeffect "fmove.l $0, %fpcr", "d,~{memory}"(i32 %control)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %bits = bitcast float %v to i32
  store i32 %bits, ptr %out, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  %after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  ret i32 %after
}

define i32 @use_indirect_sf(ptr %fn, ptr %image, i32 %flags, ptr %out, ptr %before, i32 %control) strictfp {
  %v = call float %fn(ptr %image, i32 %flags)
  call void asm sideeffect "fmove.l $0, %fpcr", "d,~{memory}"(i32 %control)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %bits = bitcast float %v to i32
  store i32 %bits, ptr %out, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  %after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  ret i32 %after
}

define i32 @use_result_df(ptr %image, i32 %flags, ptr %out, ptr %before, i32 %control) strictfp {
  %v = call double @call_produce_df(ptr %image, i32 %flags)
  call void asm sideeffect "fmove.l $0, %fpcr", "d,~{memory}"(i32 %control)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %bits = bitcast double %v to i64
  store i64 %bits, ptr %out, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %v, metadata !"fpexcept.strict")
  %after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  ret i32 %after
}

define i32 @use_clobbered_sf(ptr %image, i32 %flags, ptr %out, ptr %before, i32 %control) strictfp {
  %v = call float @call_produce_sf(ptr %image, i32 %flags)
  call void @call_clobber_fp0(i32 %control, i32 32)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %bits = bitcast float %v to i32
  store i32 %bits, ptr %out, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  ret i32 %i
}

define i32 @use_two_results(ptr %a, ptr %b, ptr %out, ptr %before) strictfp {
  %x = call float @call_produce_sf(ptr %a, i32 134234272)
  %y = call float @call_produce_sf(ptr %b, i32 32)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %xbits = bitcast float %x to i32
  %ybits = bitcast float %y to i32
  %next = getelementptr i32, ptr %out, i32 1
  store i32 %xbits, ptr %out, align 4
  store i32 %ybits, ptr %next, align 4
  %xi = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  %yi = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %y, metadata !"fpexcept.strict")
  %sum = add i32 %xi, %yi
  ret i32 %sum
}

define void @use_loop_results(ptr %images, ptr %out) strictfp {
entry:
  br label %loop
loop:
  %index = phi i32 [0, %entry], [%next, %loop]
  %previous = phi float [0.0, %entry], [%value, %loop]
  %offset = mul i32 %index, 3
  %image = getelementptr i32, ptr %images, i32 %offset
  %value = call float @call_produce_sf(ptr %image, i32 32)
  %old = bitcast float %previous to i32
  %now = bitcast float %value to i32
  %oldptr = getelementptr i32, ptr %out, i32 %index
  %nowindex = add i32 %index, 3
  %nowptr = getelementptr i32, ptr %out, i32 %nowindex
  store i32 %old, ptr %oldptr, align 4
  store i32 %now, ptr %nowptr, align 4
  %ignored = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %previous, metadata !"fpexcept.strict")
  %next = add i32 %index, 1
  %done = icmp eq i32 %next, 3
  br i1 %done, label %exit, label %loop
exit:
  ret void
}

define i32 @use_pressure_sf(ptr %image, i32 %flags, ptr %out, ptr %before, i32 %control, float %a, float %b, float %c, float %d, float %e, float %f, float %g) strictfp {
  %v = call float @call_produce_sf(ptr %image, i32 %flags)
  call void asm sideeffect "fmove.l $0, %fpcr", "d,~{memory}"(i32 %control)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %bits = bitcast float %v to i32
  store i32 %bits, ptr %out, align 4
  call void asm sideeffect "", "f,f,f,f,f,f,f,~{memory}"(float %a, float %b, float %c, float %d, float %e, float %f, float %g)
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  ret i32 %i
}

@call_result_count = external global i32
define internal float @inline_producer_sf(ptr %image, i32 %flags) alwaysinline {
  %old = load volatile i32, ptr @call_result_count, align 4
  %next = add i32 %old, 1
  store volatile i32 %next, ptr @call_result_count, align 4
  %v = call float asm sideeffect "fmovem.x ($1), %fp0\0A\09fmove.l $2, %fpsr", "={fp0},a,d,~{memory}"(ptr %image, i32 %flags)
  ret float %v
}
define i32 @use_inline_sf(ptr %image, i32 %flags, ptr %out, ptr %before, i32 %control) strictfp {
  %v = call float @inline_producer_sf(ptr %image, i32 %flags)
  call void asm sideeffect "fmove.l $0, %fpcr", "d,~{memory}"(i32 %control)
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %before, align 4
  %bits = bitcast float %v to i32
  store i32 %bits, ptr %out, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  %after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  ret i32 %after
}
