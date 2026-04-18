; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O1 < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 < %s | FileCheck %s

; Regression test for an IA-16 MUL64 mis-selection bug in
; lib/Target/X86/X86ISelDAGToDAG.cpp's ISD::SMUL_LOHI / ISD::UMUL_LOHI
; handling. That switch had no MVT::i16 arm, so on IA-16 (16-bit mode)
; an i17 multiply that type-legalized to a 32-bit result fell through
; to the MVT::i64 case, selecting MUL64r/IMUL64r and referencing the
; 64-bit physical registers %rax/%rdx. In a release-no-asserts build
; this produced "LLVM ERROR: Cannot emit physreg copy instruction"
; when the post-RA copy expander tried to lower the illegal
; inter-register-class copy.
;
; The input below is the closed-form of
;   u32 sum_to(u32 n) { u32 s=0; for (u32 i=n; i>0; i--) s+=i; return s; }
; that clang generates under -Oz for ia16-pc-msdos: the loop is
; replaced by n*n - ((n * (n-1)) >> 1), and the inner multiply is
; widened to i17 to preserve the carry bit before the right shift.
; Type legalization expands this to a 32-bit multiply that feeds a
; narrow truncation, which is exactly the shape that triggers the
; UMUL_LOHI selection path.
;
; This test guards against the 64-bit fall-through returning: neither
; mull/mulq nor any 32/64-bit register operand should appear in the
; output of a 16-bit-only target. llc itself should also not crash
; during post-RA pseudo expansion on any of the three RUN lines.

target datalayout = "e-m:e-p:16:16-p1:16:16-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-pc-msdos"

; CHECK-LABEL: sum_to:
; CHECK-NOT:   mulq
; CHECK-NOT:   mull
; CHECK-NOT:   %rax
; CHECK-NOT:   %rdx
; CHECK-NOT:   %eax
; CHECK-NOT:   %edx
; CHECK:       retw

define dso_local i16 @sum_to(i16 noundef %0) local_unnamed_addr #0 {
  %2 = mul i16 %0, %0
  %3 = zext i16 %0 to i17
  %4 = add i16 %0, -1
  %5 = zext i16 %4 to i17
  %6 = mul i17 %3, %5
  %7 = lshr i17 %6, 1
  %8 = trunc nuw i17 %7 to i16
  %9 = sub i16 %2, %8
  ret i16 %9
}

attributes #0 = { minsize mustprogress nofree norecurse nosync nounwind optsize willreturn memory(none) "frame-pointer"="all" "min-legal-vector-width"="0" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="8086" "target-features"="+16bit-mode,+cx8,+x87,-32bit-mode,-64bit-mode" }
