; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs < %s | FileCheck %s
target triple = "vax-unknown-elf"

; Minimal dynamic alloca must select without VAXISD::ADJDYNALLOC.
; The size stays symbolic (subl3 with registers) and SP is updated
; through a flags-preserving copy; RET restores the caller SP.
define ptr @dynalloc(i32 %size) {
; CHECK-LABEL: dynalloc:
; CHECK: subl3
; CHECK: insv
; CHECK: ret
entry:
  %p = alloca i8, i32 %size, align 4
  ret ptr %p
}

; Requested alignment beyond the 4-byte stack alignment aligns the new
; SP down (materialized mask via mcoml/bicl3).
define ptr @dynalloc_align16(i32 %size) {
; CHECK-LABEL: dynalloc_align16:
; CHECK: subl3
; CHECK: mcoml
; CHECK: bicl3
; CHECK: insv
; CHECK: ret
entry:
  %p = alloca i8, i32 %size, align 16
  ret ptr %p
}

declare i32 @callee(i32)

; Dynamic storage must remain usable across a nested call: volatile
; accesses bracket the call and the call sequence is emitted.
define i32 @dynalloc_call(i32 %size, i32 %v) {
; CHECK-LABEL: dynalloc_call:
; CHECK: subl3
; CHECK: calls
; CHECK: ret
entry:
  %p = alloca i8, i32 %size, align 4
  store volatile i8 42, ptr %p, align 1
  %c = call i32 @callee(i32 %v)
  %x = load volatile i8, ptr %p, align 1
  %e = zext i8 %x to i32
  %r = add i32 %e, %c
  ret i32 %r
}
