; RUN: opt -passes='loop(loop-idiom)' -S %s | FileCheck %s

target triple = "x86_64-pc-linux-gnu"

define void @write20(ptr writeonly captures(none) %p, i8 %v)
    minsize optsize "no-builtins" {
entry:
  br label %loop

loop:
  %i = phi i16 [ 0, %entry ], [ %inc, %body ]
  %done = icmp eq i16 %i, 20
  br i1 %done, label %exit, label %body

body:
  %q = getelementptr inbounds nuw i8, ptr %p, i16 %i
  store i8 %v, ptr %q, align 1
  %inc = add nuw nsw i16 %i, 1
  br label %loop

exit:
  ret void
}

; CHECK-LABEL: define void @write20(
; CHECK-NOT: @llvm.memset.inline
; CHECK: store i8 %v
