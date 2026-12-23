; RUN: opt -S -mtriple=ia16-none-elf -mcpu=8086 -passes='require<libcall-lowering-info>,atomic-expand' %s | FileCheck %s --check-prefixes=CHECK,LIB
; RUN: opt -S -mtriple=ia16-none-elf -mcpu=80486 -passes='require<libcall-lowering-info>,atomic-expand' %s | FileCheck %s --check-prefixes=CHECK,NATIVE
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -filetype=obj -verify-machineinstrs %s -o %t.8086.o
; RUN: llc -mtriple=ia16-none-elf -mcpu=80486 -filetype=obj -verify-machineinstrs %s -o %t.486.o
;
; Memory-order arguments have the target C int width. Wide operations must
; use library calls even when native word atomics are available.
target datalayout = "e-m:e-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-none-elf"

; CHECK-LABEL: define i16 @add16(
; LIB: call i16 @__atomic_fetch_add_2(ptr captures(none) %p, i16 %v, i16 5)
; NATIVE: atomicrmw add ptr %p, i16 %v seq_cst
define i16 @add16(ptr %p, i16 %v) {
  %r = atomicrmw add ptr %p, i16 %v seq_cst, align 2
  ret i16 %r
}

; CHECK-LABEL: define { i16, i1 } @cas16(
; LIB: call zeroext i1 @__atomic_compare_exchange_2(ptr captures(none) %p, ptr captures(none) {{[^,]+}}, i16 %v, i16 4, i16 2)
; NATIVE: cmpxchg ptr %p, i16 %expected, i16 %v acq_rel acquire
define { i16, i1 } @cas16(ptr %p, i16 %expected, i16 %v) {
  %r = cmpxchg ptr %p, i16 %expected, i16 %v acq_rel acquire, align 2
  ret { i16, i1 } %r
}

; CHECK-LABEL: define i32 @load32(
; CHECK: call i32 @__atomic_load_4(ptr captures(none) %p, i16 2)
define i32 @load32(ptr %p) {
  %r = load atomic i32, ptr %p acquire, align 4
  ret i32 %r
}

; CHECK-LABEL: define void @store32(
; CHECK: call void @__atomic_store_4(ptr captures(none) %p, i32 %v, i16 3)
define void @store32(ptr %p, i32 %v) {
  store atomic i32 %v, ptr %p release, align 4
  ret void
}

; CHECK-LABEL: define i8 @xchg8(
; LIB: call zeroext i8 @__atomic_exchange_1(ptr captures(none) %p, i8 zeroext %v, i16 0)
; NATIVE: atomicrmw xchg ptr %p, i8 %v monotonic
define i8 @xchg8(ptr %p, i8 %v) {
  %r = atomicrmw xchg ptr %p, i8 %v monotonic, align 1
  ret i8 %r
}

; CHECK-LABEL: define i16 @min16(
; LIB: call zeroext i1 @__atomic_compare_exchange_2({{.*}}i16 5, i16 5)
; NATIVE: cmpxchg
define i16 @min16(ptr %p, i16 %v) {
  %r = atomicrmw min ptr %p, i16 %v seq_cst, align 2
  ret i16 %r
}

; CHECK-LABEL: define i16 @function_486(
; CHECK: atomicrmw add ptr %p, i16 %v seq_cst
define i16 @function_486(ptr %p, i16 %v) #0 {
  %r = atomicrmw add ptr %p, i16 %v seq_cst, align 2
  ret i16 %r
}

; CHECK-LABEL: define i16 @function_8086(
; CHECK: call i16 @__atomic_fetch_add_2(ptr captures(none) %p, i16 %v, i16 5)
define i16 @function_8086(ptr %p, i16 %v) #1 {
  %r = atomicrmw add ptr %p, i16 %v seq_cst, align 2
  ret i16 %r
}

; CHECK-LABEL: define i32 @unaligned_add32(
; CHECK: call zeroext i1 @__atomic_compare_exchange(i16 4, {{.*}}i16 5, i16 5)
define i32 @unaligned_add32(ptr %p, i32 %v) {
  %r = atomicrmw add ptr %p, i32 %v seq_cst, align 2
  ret i32 %r
}

; CHECK-LABEL: define i16 @function_486_without_386(
; CHECK: call i16 @__atomic_fetch_add_2(ptr captures(none) %p, i16 %v, i16 5)
define i16 @function_486_without_386(ptr %p, i16 %v) #2 {
  %r = atomicrmw add ptr %p, i16 %v seq_cst, align 2
  ret i16 %r
}

attributes #0 = { "target-cpu"="i486" }
attributes #1 = { "target-cpu"="8086" }
attributes #2 = { "target-cpu"="i486" "target-features"="-isa-386" }
