; RUN: llc -filetype=obj < %s -o /dev/null
; RUN: llc < %s | FileCheck %s
; CHECK-LABEL: release:
; CHECK-NOT: (%sp)
; CHECK: testw %ax, %ax
; CHECK-NEXT: leaw {{(-?[0-9]+)?}}(%bp), %sp
; CHECK-NEXT: popw %si
; CHECK-NEXT: popw %bp
; CHECK-NEXT: js
; CHECK-NOT: (%sp)
; CHECK: retw
; ModuleID = '/tmp/epilogue-repro.c'
source_filename = "/tmp/epilogue-repro.c"
target datalayout = "e-m:e-p:16:16-p1:16:16-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-pc-msdos"

@registered = internal unnamed_addr global i1 false, align 1

; Function Attrs: minsize mustprogress nofree norecurse nosync nounwind optsize willreturn memory(write, argmem: none, inaccessiblemem: none, target_mem0: none, target_mem1: none)
define dso_local void @set() local_unnamed_addr #0 {
  store i1 true, ptr @registered, align 1
  ret void
}

; Function Attrs: minsize nounwind optsize
define dso_local range(i16 -1, 1) i16 @release() local_unnamed_addr #1 {
  %1 = alloca [9 x i16], align 2
  %2 = load i1, ptr @registered, align 1
  br i1 %2, label %3, label %9

3:                                                ; preds = %0
  call void @llvm.lifetime.start.p0(ptr nonnull %1) #5
  ; Retain the byte-loop/call shape so EFLAGS stays live across the epilogue.
  ; Non-volatile fills now use native string stores and change shrink wrapping.
  call void @llvm.memset.p0.i16(ptr noundef nonnull align 2 dereferenceable(18) %1, i8 0, i16 18, i1 true)
  %4 = call i16 @operation(ptr noundef nonnull %1) #6
  %5 = icmp slt i16 %4, 0
  br i1 %5, label %7, label %6

6:                                                ; preds = %3
  store i1 false, ptr @registered, align 1
  br label %7

7:                                                ; preds = %3, %6
  %8 = phi i16 [ 0, %6 ], [ -1, %3 ]
  call void @llvm.lifetime.end.p0(ptr nonnull %1) #5
  br label %9

9:                                                ; preds = %0, %7
  %10 = phi i16 [ %8, %7 ], [ 0, %0 ]
  ret i16 %10
}

; Function Attrs: mustprogress nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.start.p0(ptr captures(none)) #2

; Function Attrs: mustprogress nocallback nofree nounwind willreturn memory(argmem: write)
declare void @llvm.memset.p0.i16(ptr writeonly captures(none), i8, i16, i1 immarg) #3

; Function Attrs: minsize optsize
declare dso_local i16 @operation(ptr noundef) local_unnamed_addr #4

; Function Attrs: mustprogress nocallback nofree nosync nounwind willreturn memory(argmem: readwrite)
declare void @llvm.lifetime.end.p0(ptr captures(none)) #2

attributes #0 = { minsize mustprogress nofree norecurse nosync nounwind optsize willreturn memory(write, argmem: none, inaccessiblemem: none, target_mem0: none, target_mem1: none) "frame-pointer"="all" "min-legal-vector-width"="0" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="8086" "target-features"="+16bit-mode,+cx8,+x87,-32bit-mode,-64bit-mode" }
attributes #1 = { minsize nounwind optsize "frame-pointer"="all" "min-legal-vector-width"="0" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="8086" "target-features"="+16bit-mode,+cx8,+x87,-32bit-mode,-64bit-mode" }
attributes #2 = { mustprogress nocallback nofree nosync nounwind willreturn memory(argmem: readwrite) }
attributes #3 = { mustprogress nocallback nofree nounwind willreturn memory(argmem: write) }
attributes #4 = { minsize optsize "frame-pointer"="all" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="8086" "target-features"="+16bit-mode,+cx8,+x87,-32bit-mode,-64bit-mode" }
attributes #5 = { nounwind }
attributes #6 = { minsize nobuiltin nounwind optsize "no-builtins" }
