; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O1 < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 < %s | FileCheck %s

; Regression test for an IA-16 MUL64 mis-selection bug in
; lib/Target/X86/X86ISelDAGToDAG.cpp's ISD::SMUL_LOHI / ISD::UMUL_LOHI
; handling. That switch had no MVT::i16 arm, so on IA-16 (16-bit mode)
; a 16x16->32 multiply fell through to the MVT::i64 case, selecting
; MUL64r/IMUL64r and referencing the 64-bit physical registers
; %rax/%rdx. In a release-no-asserts build this produced
; "LLVM ERROR: Cannot emit physreg copy instruction" when the post-RA
; copy expander tried to lower the illegal inter-register-class copy.
;
; The input below is the closed-form of
;   u16 pick_tag(struct big __far *arr, u16 i) { return arr[i].tag; }
; where `struct big` has size 42 bytes (a 40-byte char array plus a
; u16 tag). Indexing a far-pointer array requires scaling the i16
; index by the non-power-of-two element size 42, which clang lowers
; as an i16 zext to i32 followed by a getelementptr over [42 x i8].
; The backend type-legalizes the i16*i16->i32 offset computation into
; an SMUL_LOHI/UMUL_LOHI whose result type is MVT::i16 -- exactly the
; shape that triggers the 64-bit fall-through. This is the same root
; cause as the `sum_to` crash, reached through a different front-end
; idiom (far-pointer array index rather than an i17 closed-form
; summation).
;
; This test guards against the 64-bit fall-through returning: neither
; mull/mulq nor imull/imulq nor any 32/64-bit register operand should
; appear in the output of a 16-bit-only target. llc itself should
; also not crash during post-RA pseudo expansion on any of the three
; RUN lines.

target datalayout = "e-m:e-p:16:16-p1:16:16-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-pc-msdos"

; CHECK-LABEL: pick_tag:
; CHECK-NOT:   mulq
; CHECK-NOT:   mull
; CHECK-NOT:   imulq
; CHECK-NOT:   imull
; CHECK-NOT:   %rax
; CHECK-NOT:   %rdx
; CHECK-NOT:   %eax
; CHECK-NOT:   %edx
; CHECK:       retw

define dso_local zeroext i16 @pick_tag(ptr addrspace(3) noundef readonly captures(none) %0, i16 noundef zeroext %1) local_unnamed_addr #0 {
  %3 = zext nneg i16 %1 to i32
  %4 = getelementptr inbounds nuw [42 x i8], ptr addrspace(3) %0, i32 %3
  %5 = getelementptr inbounds nuw i8, ptr addrspace(3) %4, i32 40
  %6 = load i16, ptr addrspace(3) %5, align 2
  ret i16 %6
}

attributes #0 = { minsize mustprogress nofree norecurse nosync nounwind optsize willreturn memory(argmem: read) "frame-pointer"="all" "min-legal-vector-width"="0" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="8086" "target-features"="+16bit-mode,+cx8,+x87,-32bit-mode,-64bit-mode" }
