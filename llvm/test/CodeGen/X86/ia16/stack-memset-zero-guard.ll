; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-pc-msdos"

define void @constant_nonzero() {
; CHECK-LABEL: constant_nonzero:
; CHECK-NOT: j
; CHECK-NOT: testw
; Small constant fills are now straight-line SS-relative word stores.
; CHECK-COUNT-7: movw $0, -{{[0-9]+}}(%bp)
; CHECK-NOT: j
; CHECK: callw use
entry:
  %local = alloca [14 x i8], align 2, addrspace(2)
  %generic = addrspacecast ptr addrspace(2) %local to ptr
  call void @llvm.memset.p0.i16(ptr %generic, i8 0, i16 14, i1 false)
  call void @use(ptr %generic)
  ret void
}

define void @zero_length() {
; CHECK-LABEL: zero_length:
; CHECK-NOT: %ss:
; CHECK: callw use
entry:
  %local = alloca [14 x i8], align 2, addrspace(2)
  %generic = addrspacecast ptr addrspace(2) %local to ptr
  call void @llvm.memset.p0.i16(ptr %generic, i8 0, i16 0, i1 false)
  call void @use(ptr %generic)
  ret void
}

define void @dynamic_length(i16 %length) {
; CHECK-LABEL: dynamic_length:
; CHECK: testw
; CHECK: je
; CHECK: movb $90, %ss:
entry:
  %local = alloca [32 x i8], align 2, addrspace(2)
  %generic = addrspacecast ptr addrspace(2) %local to ptr
  call void @llvm.memset.p0.i16(ptr %generic, i8 90, i16 %length, i1 false)
  call void @use(ptr %generic)
  ret void
}

declare void @llvm.memset.p0.i16(ptr writeonly, i8, i16, i1 immarg)
declare void @use(ptr)
