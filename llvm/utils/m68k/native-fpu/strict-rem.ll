target triple = "m68k-unknown-linux-gnu"
@rem_argument_bits = external global i64
@rem_argument_status = external global i32
@rem_argument_calls = external global i32
declare float @llvm.experimental.constrained.frem.f32(float, float, metadata, metadata)
declare double @llvm.experimental.constrained.frem.f64(double, double, metadata, metadata)
define void @raw_rem_f32_dynamic(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i32, ptr %a, align 4
  %bb = load i32, ptr %b, align 4
  %av = bitcast i32 %ab to float
  %bv = bitcast i32 %bb to float
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call float @llvm.experimental.constrained.frem.f32(float %av, float %bv, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  store i32 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @raw_rem_f32_nearest(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i32, ptr %a, align 4
  %bb = load i32, ptr %b, align 4
  %av = bitcast i32 %ab to float
  %bv = bitcast i32 %bb to float
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call float @llvm.experimental.constrained.frem.f32(float %av, float %bv, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  store i32 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @raw_rem_f32_zero(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i32, ptr %a, align 4
  %bb = load i32, ptr %b, align 4
  %av = bitcast i32 %ab to float
  %bv = bitcast i32 %bb to float
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call float @llvm.experimental.constrained.frem.f32(float %av, float %bv, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  store i32 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @raw_rem_f32_up(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i32, ptr %a, align 4
  %bb = load i32, ptr %b, align 4
  %av = bitcast i32 %ab to float
  %bv = bitcast i32 %bb to float
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call float @llvm.experimental.constrained.frem.f32(float %av, float %bv, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  store i32 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @raw_rem_f32_down(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i32, ptr %a, align 4
  %bb = load i32, ptr %b, align 4
  %av = bitcast i32 %ab to float
  %bv = bitcast i32 %bb to float
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call float @llvm.experimental.constrained.frem.f32(float %av, float %bv, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  store i32 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @raw_rem_f32_away(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i32, ptr %a, align 4
  %bb = load i32, ptr %b, align 4
  %av = bitcast i32 %ab to float
  %bv = bitcast i32 %bb to float
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call float @llvm.experimental.constrained.frem.f32(float %av, float %bv, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  store i32 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @unused_rem_f32(ptr %a, ptr %b) strictfp {
  %ab = load i32, ptr %a, align 4
  %bb = load i32, ptr %b, align 4
  %av = bitcast i32 %ab to float
  %bv = bitcast i32 %bb to float
  %r = call float @llvm.experimental.constrained.frem.f32(float %av, float %bv, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}
define void @observe_rem_f32(float %value) {
  %s = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store volatile i32 %s, ptr @rem_argument_status, align 4
  %raw = bitcast float %value to i32
  %wide = zext i32 %raw to i64
  store volatile i64 %wide, ptr @rem_argument_bits, align 4
  %old = load volatile i32, ptr @rem_argument_calls, align 4
  %new = add i32 %old, 1
  store volatile i32 %new, ptr @rem_argument_calls, align 4
  ret void
}
define void @call_rem_f32(ptr %a, ptr %b) strictfp {
  %ab = load i32, ptr %a, align 4
  %bb = load i32, ptr %b, align 4
  %av = bitcast i32 %ab to float
  %bv = bitcast i32 %bb to float
  %r = call float @llvm.experimental.constrained.frem.f32(float %av, float %bv, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @observe_rem_f32(float %r)
  ret void
}
define float @typed_return_rem_f32(float %av, float %bv) strictfp {
  %r = call float @llvm.experimental.constrained.frem.f32(float %av, float %bv, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret float %r
}
define void @return_rem_f32(ptr %a, ptr %b, ptr %out, ptr %returned, ptr %consumed) strictfp {
  %ab = load i32, ptr %a, align 4
  %bb = load i32, ptr %b, align 4
  %av = bitcast i32 %ab to float
  %bv = bitcast i32 %bb to float
  %r = call float @typed_return_rem_f32(float %av, float %bv)
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %returned, align 4
  %same = call float @llvm.experimental.constrained.frem.f32(float %r, float 0x7FF0000000000000, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %same to i32
  store i32 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %consumed, align 4
  ret void
}
define void @graph_rem_f32(i32 %choose, ptr %a, ptr %b, ptr %out) strictfp {
entry:
  %ab = load i32, ptr %a, align 4
  %bb = load i32, ptr %b, align 4
  %av = bitcast i32 %ab to float
  %bv = bitcast i32 %bb to float
  %condition = icmp ne i32 %choose, 0
  br i1 %condition, label %left, label %right
left:
  br label %join
right:
  br label %join
join:
  %x = phi float [ %av, %left ], [ %bv, %right ]
  %y = select i1 %condition, float %bv, float %av
  %r = call float @llvm.experimental.constrained.frem.f32(float %x, float %y, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  store i32 %bits, ptr %out, align 4
  ret void
}
define void @raw_rem_f64_dynamic(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i64, ptr %a, align 4
  %bb = load i64, ptr %b, align 4
  %av = bitcast i64 %ab to double
  %bv = bitcast i64 %bb to double
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call double @llvm.experimental.constrained.frem.f64(double %av, double %bv, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  store i64 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @raw_rem_f64_nearest(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i64, ptr %a, align 4
  %bb = load i64, ptr %b, align 4
  %av = bitcast i64 %ab to double
  %bv = bitcast i64 %bb to double
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call double @llvm.experimental.constrained.frem.f64(double %av, double %bv, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  store i64 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @raw_rem_f64_zero(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i64, ptr %a, align 4
  %bb = load i64, ptr %b, align 4
  %av = bitcast i64 %ab to double
  %bv = bitcast i64 %bb to double
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call double @llvm.experimental.constrained.frem.f64(double %av, double %bv, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  store i64 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @raw_rem_f64_up(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i64, ptr %a, align 4
  %bb = load i64, ptr %b, align 4
  %av = bitcast i64 %ab to double
  %bv = bitcast i64 %bb to double
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call double @llvm.experimental.constrained.frem.f64(double %av, double %bv, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  store i64 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @raw_rem_f64_down(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i64, ptr %a, align 4
  %bb = load i64, ptr %b, align 4
  %av = bitcast i64 %ab to double
  %bv = bitcast i64 %bb to double
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call double @llvm.experimental.constrained.frem.f64(double %av, double %bv, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  store i64 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @raw_rem_f64_away(ptr %a, ptr %b, ptr %out, ptr %before, ptr %after, ptr %control) strictfp {
  %ab = load i64, ptr %a, align 4
  %bb = load i64, ptr %b, align 4
  %av = bitcast i64 %ab to double
  %bv = bitcast i64 %bb to double
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %before, align 4
  %r = call double @llvm.experimental.constrained.frem.f64(double %av, double %bv, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  store i64 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %after, align 4
  %c = call i32 asm sideeffect "fmove.l %fpcr, $0", "=d,~{memory}"()
  store i32 %c, ptr %control, align 4
  ret void
}
define void @unused_rem_f64(ptr %a, ptr %b) strictfp {
  %ab = load i64, ptr %a, align 4
  %bb = load i64, ptr %b, align 4
  %av = bitcast i64 %ab to double
  %bv = bitcast i64 %bb to double
  %r = call double @llvm.experimental.constrained.frem.f64(double %av, double %bv, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}
define void @observe_rem_f64(double %value) {
  %s = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store volatile i32 %s, ptr @rem_argument_status, align 4
  %raw = bitcast double %value to i64
  store volatile i64 %raw, ptr @rem_argument_bits, align 4
  %old = load volatile i32, ptr @rem_argument_calls, align 4
  %new = add i32 %old, 1
  store volatile i32 %new, ptr @rem_argument_calls, align 4
  ret void
}
define void @call_rem_f64(ptr %a, ptr %b) strictfp {
  %ab = load i64, ptr %a, align 4
  %bb = load i64, ptr %b, align 4
  %av = bitcast i64 %ab to double
  %bv = bitcast i64 %bb to double
  %r = call double @llvm.experimental.constrained.frem.f64(double %av, double %bv, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @observe_rem_f64(double %r)
  ret void
}
define double @typed_return_rem_f64(double %av, double %bv) strictfp {
  %r = call double @llvm.experimental.constrained.frem.f64(double %av, double %bv, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}
define void @return_rem_f64(ptr %a, ptr %b, ptr %out, ptr %returned, ptr %consumed) strictfp {
  %ab = load i64, ptr %a, align 4
  %bb = load i64, ptr %b, align 4
  %av = bitcast i64 %ab to double
  %bv = bitcast i64 %bb to double
  %r = call double @typed_return_rem_f64(double %av, double %bv)
  %s0 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s0, ptr %returned, align 4
  %same = call double @llvm.experimental.constrained.frem.f64(double %r, double 0x7FF0000000000000, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %same to i64
  store i64 %bits, ptr %out, align 4
  %s1 = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %s1, ptr %consumed, align 4
  ret void
}
define void @graph_rem_f64(i32 %choose, ptr %a, ptr %b, ptr %out) strictfp {
entry:
  %ab = load i64, ptr %a, align 4
  %bb = load i64, ptr %b, align 4
  %av = bitcast i64 %ab to double
  %bv = bitcast i64 %bb to double
  %condition = icmp ne i32 %choose, 0
  br i1 %condition, label %left, label %right
left:
  br label %join
right:
  br label %join
join:
  %x = phi double [ %av, %left ], [ %bv, %right ]
  %y = select i1 %condition, double %bv, double %av
  %r = call double @llvm.experimental.constrained.frem.f64(double %x, double %y, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %r to i64
  store i64 %bits, ptr %out, align 4
  ret void
}
