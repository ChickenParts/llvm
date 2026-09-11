; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s

; Native IA-16 has no implicit x87 support.  Floating-point values are
; softened to integer bits and conversions use the compiler-rt libcalls even
; when the integer result itself must be split into words.

target datalayout = "e-m:e-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-none-elf"

define i32 @f32_to_i32(float %x) {
; CHECK-LABEL: f32_to_i32:
; CHECK:       callw __fixsfsi
; CHECK:       retw
  %r = fptosi float %x to i32
  ret i32 %r
}

define i32 @f32_to_u32(float %x) {
; CHECK-LABEL: f32_to_u32:
; CHECK:       callw __fixunssfsi
; CHECK:       retw
  %r = fptoui float %x to i32
  ret i32 %r
}

define i64 @f32_to_i64(float %x) {
; CHECK-LABEL: f32_to_i64:
; CHECK:       callw __fixsfdi
; CHECK:       retw
  %r = fptosi float %x to i64
  ret i64 %r
}

define i64 @f32_to_u64(float %x) {
; CHECK-LABEL: f32_to_u64:
; CHECK:       callw __fixunssfdi
; CHECK:       retw
  %r = fptoui float %x to i64
  ret i64 %r
}

define i32 @f64_to_i32(double %x) {
; CHECK-LABEL: f64_to_i32:
; CHECK:       callw __fixdfsi
; CHECK:       retw
  %r = fptosi double %x to i32
  ret i32 %r
}

define i32 @f64_to_u32(double %x) {
; CHECK-LABEL: f64_to_u32:
; CHECK:       callw __fixunsdfsi
; CHECK:       retw
  %r = fptoui double %x to i32
  ret i32 %r
}

define i64 @f64_to_i64(double %x) {
; CHECK-LABEL: f64_to_i64:
; CHECK:       callw __fixdfdi
; CHECK:       retw
  %r = fptosi double %x to i64
  ret i64 %r
}

define i64 @f64_to_u64(double %x) {
; CHECK-LABEL: f64_to_u64:
; CHECK:       callw __fixunsdfdi
; CHECK:       retw
  %r = fptoui double %x to i64
  ret i64 %r
}
