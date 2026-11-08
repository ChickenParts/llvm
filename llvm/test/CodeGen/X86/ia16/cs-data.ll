; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s | FileCheck %s

target datalayout = "e-m:e-p:16:16-p2:16:16-p3:32:16:16:16-p4:32:16-p5:16:16-p6:32:16-p7:16:16-i16:16-i32:16-A2-n8:16-S16"

@cs_word = external addrspace(7) global i16
define i16 @read_cs_global() {
; CHECK-LABEL: read_cs_global:
; CHECK: %cs:cs_word
  %v = load volatile i16, ptr addrspace(7) @cs_word
  ret i16 %v
}

; An AS7 pointer is an offset in CS, including when based on a register.
define i16 @read_cs(ptr addrspace(7) %p) {
; CHECK-LABEL: read_cs:
; CHECK: %cs:
  %v = load volatile i16, ptr addrspace(7) %p
  ret i16 %v
}

define void @write_cs(ptr addrspace(7) %p, i16 %v) {
; CHECK-LABEL: write_cs:
; CHECK: %cs:
  store volatile i16 %v, ptr addrspace(7) %p
  ret void
}

define i16 @cast_stack_to_cs() {
; CHECK-LABEL: cast_stack_to_cs:
; CHECK: %cs:
  %p = alloca i16, addrspace(2)
  %bits = ptrtoint ptr addrspace(2) %p to i16
  %q = inttoptr i16 %bits to ptr addrspace(7)
  %v = load volatile i16, ptr addrspace(7) %q
  ret i16 %v
}

define i1 @compare_stack_offset_in_cs() {
; CHECK-LABEL: compare_stack_offset_in_cs:
; CHECK: %cs:
  %p = alloca i16, addrspace(2)
  %bits = ptrtoint ptr addrspace(2) %p to i16
  %q = inttoptr i16 %bits to ptr addrspace(7)
  %v = load i16, ptr addrspace(7) %q
  %cmp = icmp eq i16 %v, 8738
  ret i1 %cmp
}

declare void @llvm.memcpy.p0.p7.i16(ptr, ptr addrspace(7), i16, i1 immarg)
define void @copy_from_cs(ptr %dst, ptr addrspace(7) %src) {
; CHECK-LABEL: copy_from_cs:
; CHECK: %cs:
  call void @llvm.memcpy.p0.p7.i16(ptr align 1 %dst, ptr addrspace(7) align 1 %src, i16 4, i1 false)
  ret void
}

define void @copy_from_cs_dynamic(ptr %dst, ptr addrspace(7) %src, i16 %size) {
; CHECK-LABEL: copy_from_cs_dynamic:
; CHECK-NOT: callw memcpy
; CHECK: %cs:
; CHECK: retw
  call void @llvm.memcpy.p0.p7.i16(ptr %dst, ptr addrspace(7) %src, i16 %size, i1 false)
  ret void
}

declare void @llvm.memmove.p7.p3.i32(ptr addrspace(7), ptr addrspace(3), i32, i1 immarg)
define void @move_far_to_cs(ptr addrspace(7) %dst, ptr addrspace(3) %src, i32 %size) {
; CHECK-LABEL: move_far_to_cs:
; CHECK-NOT: callw memmove
; CHECK: %cs:
; CHECK: retw
  call void @llvm.memmove.p7.p3.i32(ptr addrspace(7) %dst, ptr addrspace(3) %src, i32 %size, i1 false)
  ret void
}

declare void @llvm.memset.p7.i16(ptr addrspace(7), i8, i16, i1 immarg)
define void @fill_cs(ptr addrspace(7) %dst, i8 %byte, i16 %size) {
; CHECK-LABEL: fill_cs:
; CHECK-NOT: callw memset
; CHECK: %cs:
; CHECK: retw
  call void @llvm.memset.p7.i16(ptr addrspace(7) %dst, i8 %byte, i16 %size, i1 false)
  ret void
}

define ptr addrspace(3) @widen_cs(ptr addrspace(7) %p) {
; CHECK-LABEL: widen_cs:
; CHECK: movw %cs,
  %q = addrspacecast ptr addrspace(7) %p to ptr addrspace(3)
  ret ptr addrspace(3) %q
}

define ptr addrspace(7) @narrow_far(ptr addrspace(3) %p) {
; CHECK-LABEL: narrow_far:
; CHECK: %cs
; CHECK: retw
  %q = addrspacecast ptr addrspace(3) %p to ptr addrspace(7)
  ret ptr addrspace(7) %q
}

define ptr addrspace(7) @offset_from_stack(ptr addrspace(2) %p) {
; CHECK-LABEL: offset_from_stack:
; CHECK-DAG: %ss
; CHECK-DAG: %cs
; CHECK: retw
  %q = addrspacecast ptr addrspace(2) %p to ptr addrspace(7)
  ret ptr addrspace(7) %q
}
