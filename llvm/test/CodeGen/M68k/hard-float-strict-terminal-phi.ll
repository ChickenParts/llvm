; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
declare float @llvm.experimental.constrained.uitofp.f32.i32(i32, metadata, metadata)
define i32 @terminal(i1 %pick, i32 %a, i32 %b) strictfp {
; CHECK-LABEL: terminal:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove.
; CHECK-NOT: fmove.
; CHECK: rts
  br i1 %pick, label %one, label %two
one:
  %x = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %a, metadata !"round.upward", metadata !"fpexcept.strict")
  br label %join
two:
  %y = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %b, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
join:
  %v = phi float [%x, %one], [%y, %two]
  %bits = bitcast float %v to i32
  ret i32 %bits
}

declare float @llvm.experimental.constrained.sitofp.f32.i32(i32, metadata, metadata)
define void @terminal_store32(i1 %pick, i32 %a, i32 %b, ptr %out) strictfp {
; CHECK-LABEL: terminal_store32:
; CHECK: jsr {{.*}}__m68k_strict_floatsisf_raw
  br i1 %pick, label %one, label %two
one:
  %x = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %a, metadata !"round.upward", metadata !"fpexcept.strict")
  br label %join
two:
  %y = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %b, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
join:
  %v = phi float [%x, %one], [%y, %two]
  store float %v, ptr %out, align 4
  ret void
}
define float @terminal_return32(i1 %pick, i32 %a, i32 %b, ptr %out) strictfp {
; CHECK-LABEL: terminal_return32:
; CHECK: jsr {{.*}}__m68k_strict_floatsisf_raw
  br i1 %pick, label %one, label %two
one:
  %x = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %a, metadata !"round.upward", metadata !"fpexcept.strict")
  br label %join
two:
  %y = call float @llvm.experimental.constrained.sitofp.f32.i32(i32 %b, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
join:
  %v = phi float [%x, %one], [%y, %two]
; CHECK: jsr {{.*}}__m68k_strict_rawsf_to_fp
  ret float %v
}

declare double @llvm.experimental.constrained.sitofp.f64.i32(i32, metadata, metadata)
define void @terminal_store64(i1 %pick, i32 %a, i32 %b, ptr %out) strictfp {
; CHECK-LABEL: terminal_store64:
; CHECK: jsr {{.*}}__m68k_strict_floatsidf_raw
  br i1 %pick, label %one, label %two
one:
  %x = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %a, metadata !"round.upward", metadata !"fpexcept.strict")
  br label %join
two:
  %y = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %b, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
join:
  %v = phi double [%x, %one], [%y, %two]
  store double %v, ptr %out, align 4
  ret void
}
define double @terminal_return64(i1 %pick, i32 %a, i32 %b, ptr %out) strictfp {
; CHECK-LABEL: terminal_return64:
; CHECK: jsr {{.*}}__m68k_strict_floatsidf_raw
  br i1 %pick, label %one, label %two
one:
  %x = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %a, metadata !"round.upward", metadata !"fpexcept.strict")
  br label %join
two:
  %y = call double @llvm.experimental.constrained.sitofp.f64.i32(i32 %b, metadata !"round.downward", metadata !"fpexcept.strict")
  br label %join
join:
  %v = phi double [%x, %one], [%y, %two]
; CHECK: jsr {{.*}}__m68k_strict_rawdf_to_fp
  ret double %v
}
define i32 @loop_terminal(i1 %again, i32 %value, ptr %out) strictfp {
; CHECK-LABEL: loop_terminal:
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
entry:
  %initial = call float @llvm.experimental.constrained.uitofp.f32.i32(i32 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  br label %loop
loop:
  %carried = phi float [%initial, %entry], [%selected, %loop]
  %selected = select i1 %again, float %carried, float %initial
  %bits = bitcast float %selected to i32
  store i32 %bits, ptr %out, align 4
  br i1 %again, label %loop, label %exit
exit:
  ret i32 %bits
}
