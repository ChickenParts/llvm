; RUN: llc -mtriple=vax-unknown-elf -relocation-model=static -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-elf -relocation-model=static -verify-machineinstrs -filetype=obj < %s -o %t

@object = global [8 x i32] zeroinitializer, align 4
@other = global [8 x i32] zeroinitializer, align 4

define void @callee() {
  ret void
}

define ptr @address_of_global() {
; CHECK-LABEL: address_of_global:
; CHECK: movab object, %r0
  ret ptr @object
}

define ptr @address_of_function() {
; CHECK-LABEL: address_of_function:
; CHECK: movab callee, %r0
  ret ptr @callee
}

define ptr @address_with_addend() {
; CHECK-LABEL: address_with_addend:
; CHECK: movab 12+object, %r0
  %p = getelementptr i32, ptr @object, i32 3
  ret ptr %p
}

define ptr @address_with_negative_addend() {
; CHECK-LABEL: address_with_negative_addend:
; CHECK: movab -12+object, %r0
  %p = getelementptr i32, ptr @object, i32 -3
  ret ptr %p
}

define ptr @choose_global(i1 %condition) {
; CHECK-LABEL: choose_global:
; CHECK-DAG: movab object,
; CHECK-DAG: movab other,
  %p = select i1 %condition, ptr @object, ptr @other
  ret ptr %p
}

define ptr @choose_global_or_argument(i1 %condition, ptr %fallback) {
; CHECK-LABEL: choose_global_or_argument:
; CHECK: movab object,
  %p = select i1 %condition, ptr @object, ptr %fallback
  ret ptr %p
}

define i32 @load_global() {
; CHECK-LABEL: load_global:
; CHECK: movl object, %r0
  %value = load i32, ptr @object
  ret i32 %value
}

define ptr @load_and_return_address(i1 %condition) {
; CHECK-LABEL: load_and_return_address:
; CHECK: movl object,
; CHECK: movab object,
  %value = load i32, ptr @object
  %is_zero = icmp eq i32 %value, 0
  %p = select i1 %is_zero, ptr @object, ptr @other
  ret ptr %p
}

define void @call_callee() {
; CHECK-LABEL: call_callee:
; CHECK: calls $0, callee
; CHECK-NOT: movab callee
  call void @callee()
  ret void
}
