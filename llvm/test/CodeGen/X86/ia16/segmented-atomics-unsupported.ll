; RUN: not llc -mtriple=ia16-none-elf -mcpu=8086 -O0 < %s -o /dev/null \
; RUN:   2>&1 | FileCheck %s
;
; The backend does not yet provide an atomic segmented-memory ABI. Reject these
; operations deliberately instead of reaching SelectionDAG with an illegal
; packed pointer or terminating through report_fatal_error.
;
; CHECK: atomic access through an IA-16 segmented data pointer is not supported

target datalayout = "e-m:e-p:32:32-p1:16:16-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-none-elf"

define i16 @atomic_load(ptr %p) #0 {
  %value = load atomic i16, ptr %p seq_cst, align 2
  ret i16 %value
}

define void @atomic_store(ptr %p, i16 %value) #0 {
  store atomic i16 %value, ptr %p seq_cst, align 2
  ret void
}

define i16 @atomic_rmw(ptr %p, i16 %value) #0 {
  %old = atomicrmw add ptr %p, i16 %value seq_cst
  ret i16 %old
}

define i16 @atomic_cmpxchg(ptr %p, i16 %expected, i16 %desired) #0 {
  %pair = cmpxchg ptr %p, i16 %expected, i16 %desired seq_cst seq_cst
  %old = extractvalue { i16, i1 } %pair, 0
  ret i16 %old
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
