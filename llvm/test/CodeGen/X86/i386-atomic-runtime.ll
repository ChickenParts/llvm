; RUN: llc -mtriple=i386-unknown-linux-gnu -mcpu=i386 < %s \
; RUN:   | FileCheck %s --check-prefix=I386
; RUN: llc -mtriple=i386-unknown-linux-gnu -mcpu=i486 < %s \
; RUN:   | FileCheck %s --check-prefix=I486

define i32 @fetch_add(ptr %ptr, i32 %value) {
  %old = atomicrmw add ptr %ptr, i32 %value seq_cst, align 4
  ret i32 %old
}

define { i32, i1 } @compare_exchange(ptr %ptr, i32 %expected, i32 %desired) {
  %result = cmpxchg ptr %ptr, i32 %expected, i32 %desired acq_rel acquire, align 4
  ret { i32, i1 } %result
}

; The 80386 has neither XADD nor CMPXCHG; raw LLVM IR must use compiler-rt.
; I386-LABEL: fetch_add:
; I386: calll {{.*}}__atomic_fetch_add_4
; I386-NOT: xaddl
; I386-LABEL: compare_exchange:
; I386: calll {{.*}}__atomic_compare_exchange_4
; I386-NOT: cmpxchgl

; Both instructions are available from the 80486 onward.
; I486-LABEL: fetch_add:
; I486: lock xaddl
; I486-LABEL: compare_exchange:
; I486: lock cmpxchgl
