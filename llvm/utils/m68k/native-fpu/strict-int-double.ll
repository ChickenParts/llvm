target triple = "m68k-unknown-linux-gnu"
declare double @llvm.experimental.constrained.sitofp.f64.i32(i32, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i32(i32, metadata, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
declare i32 @llvm.experimental.constrained.fptoui.i32.f64(double, metadata)
declare void @take_double(double)
define void @raw_signed_dynamic(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define void @raw_unsigned_dynamic(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define void @raw_signed_nearest(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %v, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define void @raw_unsigned_nearest(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.tonearest", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define void @raw_signed_zero(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %v, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define void @raw_unsigned_zero(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.towardzero", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define void @raw_signed_down(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %v, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define void @raw_unsigned_down(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.downward", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define void @raw_signed_up(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %v, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define void @raw_unsigned_up(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.upward", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define void @raw_signed_away(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %v, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define void @raw_unsigned_away(i32 %v, ptr %out, ptr %status, ptr %converted, ptr %after) strictfp {
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.tonearestaway", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  store i64 %bits, ptr %out, align 4
  %before = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %before, ptr %status, align 4
  %i = call i32 @llvm.experimental.constrained.fptoui.i32.f64(double %f, metadata !"fpexcept.strict")
  store i32 %i, ptr %converted, align 4
  %observed = call i32 asm sideeffect "fmove.l %fpsr, $0", "=d,~{memory}"()
  store i32 %observed, ptr %after, align 4
  ret void
}
define i64 @raw_double_phi(i32 %choose, i32 %v) strictfp {
  %condition = icmp ne i32 %choose, 0
  br i1 %condition, label %unsigned, label %signed
unsigned:
  %u = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.upward", metadata !"fpexcept.strict")
  br label %join
signed:
  %s = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %v, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
join:
  %f = phi double [%u, %unsigned], [%s, %signed]
  %bits = bitcast double %f to i64
  ret i64 %bits
}
define i64 @raw_double_select(i32 %choose, i32 %v) strictfp {
  %s = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %v, metadata !"round.downward", metadata !"fpexcept.strict")
  %u = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.upward", metadata !"fpexcept.strict")
  %condition = icmp ne i32 %choose, 0
  %f = select i1 %condition, double %u, double %s
  %bits = bitcast double %f to i64
  ret i64 %bits
}
define void @raw_double_loop(ptr %values, ptr %out) strictfp {
entry:
  br label %loop
loop:
  %i = phi i32 [0, %entry], [%next, %loop]
  %p = getelementptr i32, ptr %values, i32 %i
  %v = load i32, ptr %p, align 4
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %f to i64
  %dest = getelementptr i64, ptr %out, i32 %i
  store i64 %bits, ptr %dest, align 4
  %next = add i32 %i, 1
  %done = icmp eq i32 %next, 3
  br i1 %done, label %exit, label %loop
exit:
  ret void
}
define void @raw_double_call(i32 %v) strictfp {
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @take_double(double %f)
  ret void
}
define void @raw_double_unused(i32 %v) strictfp {
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret void
}
define double @raw_double_return(i32 %v) strictfp {
  %f = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %f
}
define void @raw_double_loop_phi(ptr %values, ptr %out) strictfp {
entry:
  %initial = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 0, metadata !"round.dynamic", metadata !"fpexcept.strict")
  br label %loop
loop:
  %i = phi i32 [0, %entry], [%next, %loop]
  %previous = phi double [%initial, %entry], [%current, %loop]
  %p = getelementptr i32, ptr %values, i32 %i
  %v = load i32, ptr %p, align 4
  %current = call double @llvm.experimental.constrained.uitofp.f64.i32(i32 %v, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %previous to i64
  %dest = getelementptr i64, ptr %out, i32 %i
  store i64 %bits, ptr %dest, align 4
  %next = add i32 %i, 1
  %done = icmp eq i32 %next, 3
  br i1 %done, label %exit, label %loop
exit:
  ret void
}
