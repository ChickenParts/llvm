target triple = "m68k-unknown-linux-gnu"
declare float @llvm.experimental.constrained.sitofp.f32.i64(i64, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i64(i64, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i64(i64, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i64(i64, metadata, metadata)
declare i64 @llvm.experimental.constrained.fptosi.i64.f32(float, metadata)
declare i64 @llvm.experimental.constrained.fptoui.i64.f32(float, metadata)
declare i64 @llvm.experimental.constrained.fptosi.i64.f64(double, metadata)
declare i64 @llvm.experimental.constrained.fptoui.i64.f64(double, metadata)
declare void @strict_i64_take_f32(float)
declare void @strict_i64_take_f64(double)

define void @raw_i64_unsigned_f32_dynamic(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_unsigned_f32_nearest(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i64(i64 %input, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_unsigned_f32_zero(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i64(i64 %input, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_unsigned_f32_up(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i64(i64 %input, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_unsigned_f32_down(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i64(i64 %input, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_unsigned_f32_away(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i64(i64 %input, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_unsigned_f64_dynamic(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_unsigned_f64_nearest(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %input, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_unsigned_f64_zero(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %input, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_unsigned_f64_up(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %input, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_unsigned_f64_down(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %input, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_unsigned_f64_away(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %input, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f32_dynamic(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f32_nearest(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i64(i64 %input, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f32_zero(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i64(i64 %input, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f32_up(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i64(i64 %input, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f32_down(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i64(i64 %input, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f32_away(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i64(i64 %input, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f64_dynamic(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f64_nearest(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i64(i64 %input, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f64_zero(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i64(i64 %input, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f64_up(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i64(i64 %input, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f64_down(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i64(i64 %input, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_i64_signed_f64_away(i64 %input, ptr %out, ptr %status.out) strictfp {
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i64(i64 %input, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_f32_to_signed_i64(ptr %input, ptr %out, ptr %before.out, ptr %after.out) strictfp {
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %before.out, align 4
  %fp = load float, ptr %input, align 4
  %result = call i64 @llvm.experimental.constrained.fptosi.i64.f32(float %fp, metadata !"fpexcept.strict")
  store i64 %result, ptr %out, align 4
  %after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %after, ptr %after.out, align 4
  ret void
}

define void @raw_f32_to_unsigned_i64(ptr %input, ptr %out, ptr %before.out, ptr %after.out) strictfp {
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %before.out, align 4
  %fp = load float, ptr %input, align 4
  %result = call i64 @llvm.experimental.constrained.fptoui.i64.f32(float %fp, metadata !"fpexcept.strict")
  store i64 %result, ptr %out, align 4
  %after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %after, ptr %after.out, align 4
  ret void
}

define void @raw_f64_to_signed_i64(ptr %input, ptr %out, ptr %before.out, ptr %after.out) strictfp {
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %before.out, align 4
  %fp = load double, ptr %input, align 4
  %result = call i64 @llvm.experimental.constrained.fptosi.i64.f64(double %fp, metadata !"fpexcept.strict")
  store i64 %result, ptr %out, align 4
  %after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %after, ptr %after.out, align 4
  ret void
}

define void @raw_f64_to_unsigned_i64(ptr %input, ptr %out, ptr %before.out, ptr %after.out) strictfp {
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %before.out, align 4
  %fp = load double, ptr %input, align 4
  %result = call i64 @llvm.experimental.constrained.fptoui.i64.f64(double %fp, metadata !"fpexcept.strict")
  store i64 %result, ptr %out, align 4
  %after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %after, ptr %after.out, align 4
  ret void
}

define void @raw_call_signed_f32(i64 %input) strictfp {
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @strict_i64_take_f32(float %fp)
  ret void
}

define void @raw_call_unsigned_f32(i64 %input) strictfp {
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @strict_i64_take_f32(float %fp)
  ret void
}

define void @raw_call_signed_f64(i64 %input) strictfp {
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @strict_i64_take_f64(double %fp)
  ret void
}

define void @raw_call_unsigned_f64(i64 %input) strictfp {
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @strict_i64_take_f64(double %fp)
  ret void
}

define float @raw_return_signed_f32(i64 %input) strictfp {
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %fp
}

define float @raw_return_unsigned_f32(i64 %input) strictfp {
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %fp
}

define double @raw_return_signed_f64(i64 %input) strictfp {
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %fp
}

define double @raw_return_unsigned_f64(i64 %input) strictfp {
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %fp
}

define void @raw_unused_unsigned_f64(i64 %input) strictfp {
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %input, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}

define void @raw_roundtrip_signed_f32(i64 %input, ptr %out, ptr %before.out, ptr %after.out) strictfp {
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i64(i64 %input, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %before.out, align 4
  %result = call i64 @llvm.experimental.constrained.fptosi.i64.f32(float %fp, metadata !"fpexcept.strict")
  store i64 %result, ptr %out, align 4
  %after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %after, ptr %after.out, align 4
  ret void
}

define void @raw_roundtrip_unsigned_f64(i64 %input, ptr %out, ptr %before.out, ptr %after.out) strictfp {
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %input, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %before.out, align 4
  %result = call i64 @llvm.experimental.constrained.fptoui.i64.f64(double %fp, metadata !"fpexcept.strict")
  store i64 %result, ptr %out, align 4
  %after = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %after, ptr %after.out, align 4
  ret void
}

define void @raw_select_i64_f32(i32 %choose, i64 %signed.input, i64 %unsigned.input, ptr %out, ptr %status.out) strictfp {
  %s = call float @llvm.experimental.constrained.sitofp.f32.i64(i64 %signed.input, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %u = call float @llvm.experimental.constrained.uitofp.f32.i64(i64 %unsigned.input, metadata !"round.upward", metadata !"fpexcept.strict")
  %condition = icmp ne i32 %choose, 0
  %fp = select i1 %condition, float %u, float %s
  %bits = bitcast float %fp to i32
  store i32 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}

define void @raw_phi_i64_f64(i32 %choose, i64 %input, ptr %out, ptr %status.out) strictfp {
  %condition = icmp ne i32 %choose, 0
  br i1 %condition, label %unsigned, label %signed
unsigned:
  %u = call double @llvm.experimental.constrained.uitofp.f64.i64(i64 %input, metadata !"round.upward", metadata !"fpexcept.strict")
  br label %join
signed:
  %s = call double @llvm.experimental.constrained.sitofp.f64.i64(i64 %input, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
join:
  %fp = phi double [ %u, %unsigned ], [ %s, %signed ]
  %bits = bitcast double %fp to i64
  store i64 %bits, ptr %out, align 4
  %status = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %status, ptr %status.out, align 4
  ret void
}
