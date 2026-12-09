; RUN: llc -mtriple=vax-unknown-chickenos -stop-after=atomic-expand %s -o - | FileCheck %s --check-prefix=IR
; RUN: llc -mtriple=vax-unknown-chickenos -verify-machineinstrs %s -o - | FileCheck %s --check-prefix=ASM

define i32 @load_acquire(ptr addrspace(1) %p) {
; IR-LABEL: define i32 @load_acquire(
; IR: addrspacecast ptr addrspace(1) %p to ptr
; IR: call i32 @__atomic_load_4(ptr {{.*}}, i32 2)
; ASM-LABEL: load_acquire:
; ASM: calls $2, __atomic_load_4
  %v = load atomic i32, ptr addrspace(1) %p acquire, align 4
  ret i32 %v
}

define void @store_release(ptr %p, i16 %v) {
; IR-LABEL: define void @store_release(
; IR: call void @__atomic_store_2(ptr %p, i16 %v, i32 3)
; ASM-LABEL: store_release:
; ASM: calls $3, __atomic_store_2
  store atomic i16 %v, ptr %p release, align 2
  ret void
}

define i64 @fetch_add(ptr %p, i64 %v) {
; IR-LABEL: define i64 @fetch_add(
; IR: call i64 @__atomic_fetch_add_8(ptr %p, i64 %v, i32 4)
; ASM-LABEL: fetch_add:
; ASM: calls $4, __atomic_fetch_add_8
  %old = atomicrmw add ptr %p, i64 %v acq_rel, align 8
  ret i64 %old
}

define i1 @compare_exchange(ptr %p, i32 %expected, i32 %desired) {
; IR-LABEL: define i1 @compare_exchange(
; IR: call zeroext i1 @__atomic_compare_exchange_4(ptr %p, ptr {{.*}}, i32 %desired, i32 5, i32 2)
; ASM-LABEL: compare_exchange:
; ASM: calls $5, __atomic_compare_exchange_4
  %pair = cmpxchg ptr %p, i32 %expected, i32 %desired seq_cst acquire
  %ok = extractvalue { i32, i1 } %pair, 1
  ret i1 %ok
}

define i64 @load_longword_aligned(ptr %p) {
; IR-LABEL: define i64 @load_longword_aligned(
; IR: call void @__atomic_load(i32 8, ptr %p, ptr {{.*}}, i32 0)
; ASM-LABEL: load_longword_aligned:
; ASM: calls $4, __atomic_load
  %v = load atomic i64, ptr %p monotonic, align 4
  ret i64 %v
}

define void @system_fence() {
; ASM-LABEL: system_fence:
; ASM: calls $0, __sync_synchronize
; ASM: ret
  fence seq_cst
  ret void
}

define void @signal_fence() {
; ASM-LABEL: signal_fence:
; ASM-NOT: calls
; ASM: MEMBARRIER
; ASM-NOT: calls
; ASM: ret
  fence syncscope("singlethread") seq_cst
  ret void
}
