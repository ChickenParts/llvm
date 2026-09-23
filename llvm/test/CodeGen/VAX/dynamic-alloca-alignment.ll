; RUN: llc -mtriple=vax-unknown-elf -O0 -asm-verbose=false < %s | FileCheck %s

target triple = "vax-unknown-elf"

define ptr @dynamic_alloca_align16(i32 %size) {
entry:
  %p = alloca i8, i32 %size, align 16
  ret ptr %p
}

; CHECK-LABEL: dynamic_alloca_align16:
; CHECK: subl3
; CHECK: movl $-16,
; CHECK: bicl3
; CHECK: insv
; CHECK: ret

define ptr @dynamic_alloca_align32(i32 %size) {
entry:
  %p = alloca i8, i32 %size, align 32
  ret ptr %p
}

; CHECK-LABEL: dynamic_alloca_align32:
; CHECK: subl3
; CHECK: movl $-32,
; CHECK: bicl3
; CHECK: insv
; CHECK: ret
