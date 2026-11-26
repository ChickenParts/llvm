; RUN: llc -mtriple=ia16-pc-msdos -O2 -filetype=asm %s -o - | FileCheck %s
;
; Reduced post-LTO IR from ChickenDOS issue #350. The shift is two-address: its
; input is byte-capable, while its result is used as an address. The copy for
; the tied operand must use the instruction's GR16 constraint instead of
; inheriting the source vreg's GR16_ABCD class, which would restrict the copy
; to BX and make greedy register allocation fail.
;
; CHECK-LABEL: int21_fcb_read_entry_:

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16:16:16-p4:32:16-p5:16:16-p6:32:16-p7:16:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-pc-msdos"

declare i8 @llvm.x86.far.load.i8(i16, i16) addrspace(1) nounwind memory(read)
declare i16 @llvm.umin.i16(i16, i16) addrspace(1) nocallback nocreateundeforpoison nofree nosync nounwind speculatable willreturn memory(none)

define x86_watcallcc i16 @int21_fcb_read_entry_(i16 %0) addrspace(1) {
  %2 = tail call addrspace(1) i8 @llvm.x86.far.load.i8(i16 0, i16 0)
  %3 = zext i8 %2 to i16
  %4 = shl i16 %3, 8
  %5 = or i16 %4, %3
  br label %6

6:
  %7 = getelementptr [32 x i8], ptr null, i16 %5
  %8 = getelementptr i8, ptr %7, i16 6
  %9 = load volatile i1, ptr %7, align 1
  %10 = load volatile i1, ptr %7, align 1
  %11 = call x86_watcallcc addrspace(6) i16 null(i16 0, i16 0, i16 0, i16 0)
  %12 = call addrspace(1) i16 @llvm.umin.i16(i16 %0, i16 1)
  %13 = call x86_watcallcc addrspace(1) i16 null(ptr null, ptr %8, i16 0, i16 %12)
  ret i16 0
}
