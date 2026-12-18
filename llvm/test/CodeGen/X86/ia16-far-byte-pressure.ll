; RUN: llc -mcpu=8086 -verify-machineinstrs -filetype=obj %s -o %t.obj
; Regression for #440 and #442. Keep the induction variable spillable when
; it is used both as a 16-bit address and through its low byte.
target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16:16-p4:32:16:16-p5:16:16-p6:32:16:16-p7:16:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-pc-none-omf"
@array = internal global [3000 x i8] zeroinitializer, align 1
declare fastcc void @initial(ptr addrspace(2), i8, i16, i16) addrspace(1)
declare fastcc void @table(i8, ptr) addrspace(1)
define fastcc void @probe(i16 %frame) addrspace(1) minsize optsize "frame-pointer"="all" {
entry:
  %tmp = alloca [20 x i8], align 2, addrspace(2)
  %move = alloca [6 x i8], align 1, addrspace(2)
  call fastcc addrspace(1) void @initial(ptr addrspace(2) %tmp, i8 67, i16 4, i16 0)
  br label %loop
loop:
  %index = phi i16 [ 0, %entry ], [ %inc, %body ]
  %done = icmp eq i16 %index, 3000
  br i1 %done, label %cleanup, label %body
body:
  %byte = trunc i16 %index to i8
  %pattern = xor i8 %byte, -91
  %ptr = getelementptr [3000 x i8], ptr @array, i16 0, i16 %index
  store i8 %pattern, ptr %ptr
  %inc = add nuw nsw i16 %index, 1
  br label %loop
cleanup:
  %near = addrspacecast ptr addrspace(2) %move to ptr
  store i16 3000, ptr %near, align 1
  %offset = getelementptr i8, ptr %near, i16 2
  store i16 0, ptr %offset, align 1
  call fastcc addrspace(1) void @table(i8 0, ptr %near)
  call fastcc addrspace(1) void @table(i8 0, ptr %near)
  %seg = zext i16 %frame to i32
  %far = shl nuw i32 %seg, 16
  %page = inttoptr i32 %far to ptr addrspace(3)
  %p = getelementptr i8, ptr addrspace(3) %page, i16 15000
  %v = load volatile i8, ptr addrspace(3) %p
  %eq = icmp eq i8 %v, 0
  br i1 %eq, label %second, label %end
second:
  %q = getelementptr i8, ptr addrspace(3) %page, i16 16383
  %w = load volatile i8, ptr addrspace(3) %q
  br label %end
end:
  store i16 ptrtoint (ptr @array to i16), ptr %offset, align 1
  call fastcc addrspace(1) void @table(i8 1, ptr %near)
  ret void
}
