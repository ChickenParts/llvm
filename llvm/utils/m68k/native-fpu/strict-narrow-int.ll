target triple = "m68k-unknown-linux-gnu"
declare float @llvm.experimental.constrained.sitofp.f32.i1(i1, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i1(i1, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i1(i1, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i1(i1, metadata, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i7(i7, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i7(i7, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i7(i7, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i7(i7, metadata, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i8(i8, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i8(i8, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i8(i8, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i8(i8, metadata, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i16(i16, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i16(i16, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i16(i16, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i16(i16, metadata, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i24(i24, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i24(i24, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i24(i24, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i24(i24, metadata, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i31(i31, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i31(i31, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i31(i31, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i31(i31, metadata, metadata)
declare i1 @llvm.experimental.constrained.fptosi.i1.f32(float, metadata)
declare i1 @llvm.experimental.constrained.fptosi.i1.f64(double, metadata)
declare i1 @llvm.experimental.constrained.fptoui.i1.f32(float, metadata)
declare i1 @llvm.experimental.constrained.fptoui.i1.f64(double, metadata)
declare i7 @llvm.experimental.constrained.fptosi.i7.f32(float, metadata)
declare i7 @llvm.experimental.constrained.fptosi.i7.f64(double, metadata)
declare i7 @llvm.experimental.constrained.fptoui.i7.f32(float, metadata)
declare i7 @llvm.experimental.constrained.fptoui.i7.f64(double, metadata)
declare i8 @llvm.experimental.constrained.fptosi.i8.f32(float, metadata)
declare i8 @llvm.experimental.constrained.fptosi.i8.f64(double, metadata)
declare i8 @llvm.experimental.constrained.fptoui.i8.f32(float, metadata)
declare i8 @llvm.experimental.constrained.fptoui.i8.f64(double, metadata)
declare i16 @llvm.experimental.constrained.fptosi.i16.f32(float, metadata)
declare i16 @llvm.experimental.constrained.fptosi.i16.f64(double, metadata)
declare i16 @llvm.experimental.constrained.fptoui.i16.f32(float, metadata)
declare i16 @llvm.experimental.constrained.fptoui.i16.f64(double, metadata)
declare i24 @llvm.experimental.constrained.fptosi.i24.f32(float, metadata)
declare i24 @llvm.experimental.constrained.fptosi.i24.f64(double, metadata)
declare i24 @llvm.experimental.constrained.fptoui.i24.f32(float, metadata)
declare i24 @llvm.experimental.constrained.fptoui.i24.f64(double, metadata)
declare i31 @llvm.experimental.constrained.fptosi.i31.f32(float, metadata)
declare i31 @llvm.experimental.constrained.fptosi.i31.f64(double, metadata)
declare i31 @llvm.experimental.constrained.fptoui.i31.f32(float, metadata)
declare i31 @llvm.experimental.constrained.fptoui.i31.f64(double, metadata)

define void @raw_to_unsigned_i1_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i1(i1 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i1_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i1(i1 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i1_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i1(i1 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i1_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i1(i1 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i1_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i1(i1 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i1_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i1(i1 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i1_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i1(i1 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i1_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i1(i1 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i1_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i1(i1 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i1_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i1(i1 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i1_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i1(i1 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i1_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i1(i1 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i1(i1 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i1(i1 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i1(i1 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i1(i1 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i1(i1 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i1(i1 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i1(i1 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i1(i1 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i1(i1 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i1(i1 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i1(i1 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i1_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i1
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i1(i1 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i7(i7 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i7(i7 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i7(i7 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i7(i7 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i7(i7 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i7(i7 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i7(i7 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i7(i7 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i7(i7 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i7(i7 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i7(i7 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i7_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i7(i7 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i7(i7 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i7(i7 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i7(i7 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i7(i7 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i7(i7 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i7(i7 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i7(i7 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i7(i7 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i7(i7 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i7(i7 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i7(i7 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i7_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i7(i7 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i8(i8 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i8(i8 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i8(i8 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i8(i8 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i8(i8 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i8(i8 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i8(i8 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i8(i8 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i8(i8 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i8(i8 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i8(i8 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i8_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i8(i8 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i8(i8 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i8(i8 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i8(i8 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i8(i8 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i8(i8 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i8(i8 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i8(i8 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i8(i8 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i8(i8 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i8(i8 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i8(i8 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i8_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i8
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i8(i8 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i16(i16 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i16(i16 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i16(i16 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i16(i16 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i16(i16 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i16(i16 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i16(i16 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i16(i16 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i16(i16 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i16(i16 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i16(i16 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i16_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i16(i16 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i16(i16 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i16(i16 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i16(i16 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i16(i16 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i16(i16 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i16(i16 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i16(i16 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i16(i16 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i16(i16 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i16(i16 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i16(i16 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i16_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i16
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i16(i16 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i24(i24 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i24(i24 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i24(i24 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i24(i24 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i24(i24 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i24(i24 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i24(i24 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i24(i24 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i24(i24 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i24(i24 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i24(i24 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i24_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i24(i24 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i24(i24 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i24(i24 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i24(i24 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i24(i24 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i24(i24 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i24(i24 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i24(i24 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i24(i24 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i24(i24 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i24(i24 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i24(i24 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i24_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i24
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i24(i24 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i31(i31 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i31(i31 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i31(i31 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i31(i31 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i31(i31 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i31(i31 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i31(i31 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i31(i31 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i31(i31 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i31(i31 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i31(i31 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_unsigned_i31_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i31(i31 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f32_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i31(i31 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f32_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i31(i31 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f32_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i31(i31 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f32_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i31(i31 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f32_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i31(i31 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f32_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i31(i31 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f64_dynamic(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i31(i31 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f64_nearest(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i31(i31 %narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f64_zero(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i31(i31 %narrow, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f64_up(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i31(i31 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f64_down(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i31(i31 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_to_signed_i31_f64_away(i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i31
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i31(i31 %narrow, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i1_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i1 @llvm.experimental.constrained.fptosi.i1.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i1 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i1_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i1 @llvm.experimental.constrained.fptosi.i1.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i1 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i1_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i1 @llvm.experimental.constrained.fptoui.i1.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i1 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i1_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i1 @llvm.experimental.constrained.fptoui.i1.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i1 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i7_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i7 @llvm.experimental.constrained.fptosi.i7.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i7 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i7_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i7 @llvm.experimental.constrained.fptosi.i7.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i7 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i7_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i7 @llvm.experimental.constrained.fptoui.i7.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i7 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i7_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i7 @llvm.experimental.constrained.fptoui.i7.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i7 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i8_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i8 @llvm.experimental.constrained.fptosi.i8.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i8 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i8_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i8 @llvm.experimental.constrained.fptosi.i8.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i8 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i8_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i8 @llvm.experimental.constrained.fptoui.i8.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i8 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i8_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i8 @llvm.experimental.constrained.fptoui.i8.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i8 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i16_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i16 @llvm.experimental.constrained.fptosi.i16.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i16 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i16_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i16 @llvm.experimental.constrained.fptosi.i16.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i16 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i16_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i16 @llvm.experimental.constrained.fptoui.i16.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i16 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i16_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i16 @llvm.experimental.constrained.fptoui.i16.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i16 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i24_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i24 @llvm.experimental.constrained.fptosi.i24.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i24 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i24_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i24 @llvm.experimental.constrained.fptosi.i24.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i24 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i24_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i24 @llvm.experimental.constrained.fptoui.i24.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i24 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i24_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i24 @llvm.experimental.constrained.fptoui.i24.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i24 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i31_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i31 @llvm.experimental.constrained.fptosi.i31.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i31 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_signed_i31_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i31 @llvm.experimental.constrained.fptosi.i31.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i31 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i31_f32(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i32, ptr %input, align 4
  %fp = bitcast i32 %raw to float
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i31 @llvm.experimental.constrained.fptoui.i31.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i31 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_from_unsigned_i31_f64(ptr %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %raw = load i64, ptr %input, align 4
  %fp = bitcast i64 %raw to double
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %narrow = call i31 @llvm.experimental.constrained.fptoui.i31.f64(double %fp, metadata !"fpexcept.strict")
  %result = zext i31 %narrow to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_unused_to_unsigned_i31_f32_dynamic(i32 %input) strictfp {
  %narrow = trunc i32 %input to i31
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i31(i31 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}

define void @raw_select_to_i7_f32(i32 %choose, i32 %signed.input, i32 %unsigned.input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %signed.narrow = trunc i32 %signed.input to i7
  %unsigned.narrow = trunc i32 %unsigned.input to i7
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %signed.fp = call float @llvm.experimental.constrained.sitofp.f32.i7(i7 %signed.narrow, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %unsigned.fp = call float @llvm.experimental.constrained.uitofp.f32.i7(i7 %unsigned.narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  %condition = icmp ne i32 %choose, 0
  %selected = select i1 %condition, float %unsigned.fp, float %signed.fp
  %bits = bitcast float %selected to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_phi_to_i7_f32(i32 %choose, i32 %input, ptr %out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
entry:
  %narrow = trunc i32 %input to i7
  %condition = icmp ne i32 %choose, 0
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  br i1 %condition, label %unsigned, label %signed
unsigned:
  %u = call float @llvm.experimental.constrained.uitofp.f32.i7(i7 %narrow, metadata !"round.upward", metadata !"fpexcept.strict")
  br label %join
signed:
  %s = call float @llvm.experimental.constrained.sitofp.f32.i7(i7 %narrow, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
join:
  %selected = phi float [ %u, %unsigned ], [ %s, %signed ]
  %bits = bitcast float %selected to i32
  store i32 %bits, ptr %out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}

define void @raw_roundtrip_signed_i7_f32(i32 %input, ptr %result.out, ptr %status.before.out, ptr %status.after.out, ptr %control.before.out, ptr %control.after.out) strictfp {
  %narrow = trunc i32 %input to i7
  %control.before = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.before, ptr %control.before.out, align 4
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i7(i7 %narrow, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %status.before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.before, ptr %status.before.out, align 4
  %converted = call i7 @llvm.experimental.constrained.fptosi.i7.f32(float %fp, metadata !"fpexcept.strict")
  %result = zext i7 %converted to i32
  store i32 %result, ptr %result.out, align 4
  %status.after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status.after, ptr %status.after.out, align 4
  %control.after = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %control.after, ptr %control.after.out, align 4
  ret void
}
