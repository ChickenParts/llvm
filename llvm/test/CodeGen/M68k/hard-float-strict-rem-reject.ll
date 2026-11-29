; RUN: split-file %s %t
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/ignore.ll -o /dev/null
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll | FileCheck %s --check-prefix=MAYTRAP
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/maytrap.ll | FileCheck %s --check-prefix=MAYTRAP
; RUN: not llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/vector.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/fp80.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/unsafe_producer.ll 2>&1 | FileCheck %s --check-prefix=ERR
; RUN: not llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %t/non_c_escape.ll 2>&1 | FileCheck %s --check-prefix=ERR
; ERR: M68k hard-float cannot safely lower constrained operation
; MAYTRAP-LABEL: maytrap:
; MAYTRAP-NOT: fmove
; MAYTRAP: jsr {{.*}}__m68k_strict_remdf_raw

;--- ignore.ll
declare float @llvm.experimental.constrained.frem.f32(float, float, metadata, metadata)
define float @ignore(float %a, float %b) strictfp {
  %r = call float @llvm.experimental.constrained.frem.f32(float %a, float %b, metadata !"round.tonearest", metadata !"fpexcept.ignore")
  ret float %r
}

;--- maytrap.ll
declare double @llvm.experimental.constrained.frem.f64(double, double, metadata, metadata)
define i64 @maytrap(double %a, double %b) strictfp {
  %r = call double @llvm.experimental.constrained.frem.f64(double %a, double %b, metadata !"round.dynamic", metadata !"fpexcept.maytrap")
  %bits = bitcast double %r to i64
  ret i64 %bits
}

;--- vector.ll
declare <2 x float> @llvm.experimental.constrained.frem.v2f32(<2 x float>, <2 x float>, metadata, metadata)
define <2 x float> @vector(<2 x float> %a, <2 x float> %b) strictfp {
  %r = call <2 x float> @llvm.experimental.constrained.frem.v2f32(<2 x float> %a, <2 x float> %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret <2 x float> %r
}

;--- fp80.ll
declare x86_fp80 @llvm.experimental.constrained.frem.f80(x86_fp80, x86_fp80, metadata, metadata)
define x86_fp80 @fp80(x86_fp80 %a, x86_fp80 %b) strictfp {
  %r = call x86_fp80 @llvm.experimental.constrained.frem.f80(x86_fp80 %a, x86_fp80 %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret x86_fp80 %r
}

;--- unsafe_producer.ll
declare float @llvm.experimental.constrained.frem.f32(float, float, metadata, metadata)
define i32 @unsafe_producer(float %a, float %b) strictfp {
  %ordinary = fadd float %a, %b
  %r = call float @llvm.experimental.constrained.frem.f32(float %ordinary, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %r to i32
  ret i32 %bits
}

;--- non_c_escape.ll
declare float @llvm.experimental.constrained.frem.f32(float, float, metadata, metadata)
declare fastcc void @consume(float)
define void @non_c_escape(float %a, float %b) strictfp {
  %r = call float @llvm.experimental.constrained.frem.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call fastcc void @consume(float %r)
  ret void
}
