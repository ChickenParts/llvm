; ChickenOS on ARM is always EABI, whatever the environment (none for the kernel, -mlibc, -gnu): the AEABI run-time helpers, EHABI
; unwind tables, and libc memcpy (as for the GNU/musl EABI family, not the bare-metal __aeabi_memcpy).
; RUN: llc -mtriple=armv7-unknown-chickenos -float-abi=soft -mattr=+soft-float < %s | FileCheck %s
; RUN: llc -mtriple=armv7-unknown-chickenos-mlibc -float-abi=soft -mattr=+soft-float < %s | FileCheck %s
; RUN: llc -mtriple=armv7-unknown-chickenos-gnu -float-abi=soft -mattr=+soft-float < %s | FileCheck %s

; CHECK-LABEL: ldiv:
; CHECK: bl __aeabi_ldivmod
define i64 @ldiv(i64 %a, i64 %b) {
  %r = sdiv i64 %a, %b
  ret i64 %r
}

; CHECK-LABEL: dadd:
; CHECK: bl __aeabi_dadd
define double @dadd(double %a, double %b) {
  %r = fadd double %a, %b
  ret double %r
}

; CHECK-LABEL: copy:
; CHECK: bl memcpy
; CHECK-NOT: __aeabi_memcpy
define void @copy(ptr %d, ptr %s, i32 %n) {
  call void @llvm.memcpy.p0.p0.i32(ptr %d, ptr %s, i32 %n, i1 false)
  ret void
}

; CHECK-LABEL: unwinds:
; CHECK: .fnstart
; CHECK: .fnend
define void @unwinds() uwtable {
  call void @ext()
  ret void
}

declare void @ext()
declare void @llvm.memcpy.p0.p0.i32(ptr, ptr, i32, i1)
