; RUN: llc -mtriple=vax-unknown-chickenos -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-chickenos -verify-machineinstrs -filetype=obj < %s -o %t

declare void @fill(ptr)
declare void @use(ptr, ptr)

define i32 @aligned_field() {
; CHECK-LABEL: aligned_field:
; CHECK: .short 192
; CHECK: bicl3 $7, %sp, %r6
; CHECK: movab {{-?[0-9]+}}(%r6),
; CHECK: calls $1, fill
; CHECK: ret
  %slot = alloca { i32, i32, i64 }, align 8
  call void @fill(ptr %slot)
  %field = getelementptr inbounds { i32, i32, i64 }, ptr %slot, i32 0, i32 1
  %result = load i32, ptr %field, align 4
  ret i32 %result
}

define void @aligned_with_vla(i32 %size) {
; CHECK-LABEL: aligned_with_vla:
; CHECK: bicl3 $15, %sp, %r6
; CHECK: movl 4(%ap),
; CHECK: movab {{-?[0-9]+}}(%r6),
; CHECK: calls $2, use
; CHECK: ret
  %slot = alloca i32, align 16
  %dynamic = alloca i8, i32 %size, align 4
  call void @use(ptr %slot, ptr %dynamic)
  ret void
}

define void @naturally_aligned() {
; CHECK-LABEL: naturally_aligned:
; CHECK-NOT: bicl3
; CHECK: movab {{-?[0-9]+}}(%fp),
; CHECK: calls $1, fill
; CHECK: ret
  %slot = alloca i32, align 4
  call void @fill(ptr %slot)
  ret void
}
