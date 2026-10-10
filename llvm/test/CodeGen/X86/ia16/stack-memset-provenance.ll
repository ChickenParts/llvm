; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s
;
; Only generic memset pointers derived from stack allocas are reinterpreted as
; SS-relative. Generic near pointers keep the normal DS/libc ABI.

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-pc-msdos"

define void @stack_memset(ptr %p) {
; CHECK-LABEL: stack_memset:
; CHECK-NOT: callw memset
; CHECK: movb $0, %ss:
; CHECK-NOT: callw memset
entry:
  %local = alloca [136 x i8], align 2, addrspace(2)
  %generic = addrspacecast ptr addrspace(2) %local to ptr
  call void @llvm.memset.p0.i16(ptr align 2 %generic, i8 0, i16 136, i1 false)
  ret void
}

define void @stack_memset_gep() {
; CHECK-LABEL: stack_memset_gep:
; CHECK-NOT: callw memset
; CHECK: movb $90, %ss:
; CHECK-NOT: callw memset
entry:
  %local = alloca [138 x i8], align 2, addrspace(2)
  %generic = addrspacecast ptr addrspace(2) %local to ptr
  %unaligned = getelementptr i8, ptr %generic, i16 1
  call void @llvm.memset.p0.i16(ptr align 1 %unaligned, i8 90, i16 137, i1 false)
  ret void
}

define void @stack_memset_volatile() {
; CHECK-LABEL: stack_memset_volatile:
; CHECK-NOT: callw memset
; CHECK: movb $-91, %ss:
; CHECK-NOT: callw memset
entry:
  %local = alloca [8 x i8], align 2, addrspace(2)
  %generic = addrspacecast ptr addrspace(2) %local to ptr
  call void @llvm.memset.p0.i16(ptr align 2 %generic, i8 165, i16 8, i1 true)
  ret void
}

define void @ordinary_near_memset(ptr %p) {
; CHECK-LABEL: ordinary_near_memset:
; CHECK: callw memset
entry:
  call void @llvm.memset.p0.i16(ptr %p, i8 0, i16 136, i1 false)
  ret void
}

declare void @llvm.memset.p0.i16(ptr writeonly, i8, i16, i1 immarg)
declare ptr @memset(ptr, i16, i16)
