; REQUIRES: m68k-registered-target
; RUN: %clang -target m68k-linux-gnu -mcpu=M68040 -mhard-float -O2 -S -x ir %s -o - | FileCheck %s
; RUN: %clang -target m68k-linux-gnu -mcpu=M68040 -mhard-float -O2 -S -emit-llvm -x ir %s -o - | FileCheck %s --check-prefix=IR
target triple = "m68k-unknown-linux-gnu"
declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define internal float @producer(ptr %p, i32 %flags) alwaysinline {
  %v = call float asm sideeffect "fmovem.x ($1), %fp0\0A\09fmove.l $2, %fpsr", "={fp0},a,d,~{memory}"(ptr %p, i32 %flags)
  ret float %v
}
define i32 @inline_result(ptr %p, i32 %flags) strictfp {
; CHECK-LABEL: inline_result:
; CHECK: fmovem.x
; CHECK: fmove.l {{.*}}%fpsr
; CHECK-NOT: fmove.s
; CHECK-NOT: fmove.d
; CHECK-NOT: fmove.x
; CHECK: fmovem.x %fp0,
; CHECK: fmove.l %fpcr,
; CHECK: jsr {{.*}}__m68k_fp80_to_sf_bits
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; IR-LABEL: define i32 @inline_result
; IR: [[SLOT:%[^ ]+]] = alloca [4 x i32], align 4
; IR-NOT: call float @producer
; IR: call float asm sideeffect "fmovem.x
; IR: store i32 0, ptr [[SLOT]], align 4
; IR: call void asm sideeffect "fmovem.x
; IR: [[W0:%[^ ]+]] = load i32, ptr [[SLOT]], align 4
; IR: [[P1:%[^ ]+]] = getelementptr inbounds {{(nuw )?}}i8, ptr [[SLOT]], i32 4
; IR: [[W1:%[^ ]+]] = load i32, ptr [[P1]], align 4
; IR: [[P2:%[^ ]+]] = getelementptr inbounds {{(nuw )?}}i8, ptr [[SLOT]], i32 8
; IR: [[W2:%[^ ]+]] = load i32, ptr [[P2]], align 4
; IR: [[P3:%[^ ]+]] = getelementptr inbounds {{(nuw )?}}i8, ptr [[SLOT]], i32 12
; IR: [[W3:%[^ ]+]] = load i32, ptr [[P3]], align 4
; IR: call i32 @__m68k_fp80_to_sf_bits(i32 [[W0]], i32 [[W1]], i32 [[W2]], i32 [[W3]])
; IR: call i32 @__m68k_strict_fixsfsi_bits
  %f = call float @producer(ptr %p, i32 %flags)
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %f, metadata !"fpexcept.strict")
  ret i32 %r
}
