; RUN: not llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s 2>&1 | FileCheck %s
; CHECK: M68k hard-float cannot safely lower constrained operation

declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)

define i32 @mixed_ordinary_use(ptr %in) strictfp {
  %v = load volatile float, ptr %in, align 1
  %ordinary = fadd float %v, 1.0
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  %bits = bitcast float %ordinary to i32
  %sum = add i32 %r, %bits
  ret i32 %sum
}
