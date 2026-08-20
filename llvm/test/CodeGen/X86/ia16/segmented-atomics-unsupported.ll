; RUN: not llc -mtriple=ia16-none-elf -mcpu=8086 -O0 < %s -o /dev/null 2>&1 | FileCheck %s
;
; There is no atomic segmented-memory ABI yet. Reject far/default-far and huge
; operations deliberately instead of silently emitting non-atomic byte loops or
; reaching SelectionDAG with an illegal packed pointer.
;
; CHECK: atomic access through an IA-16 {{(segmented data|huge)}} pointer is not supported

target datalayout = "e-m:e-p:32:32-p1:16:16-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-none-elf"

define i16 @atomic_default_far_load(ptr %p) #0 {
  %value = load atomic i16, ptr %p seq_cst, align 2
  ret i16 %value
}

define void @atomic_huge_store(ptr addrspace(4) %p, i16 %value) #0 {
  store atomic i16 %value, ptr addrspace(4) %p seq_cst, align 2
  ret void
}

define i16 @atomic_huge_rmw(ptr addrspace(4) %p, i16 %value) #0 {
  %old = atomicrmw add ptr addrspace(4) %p, i16 %value seq_cst
  ret i16 %old
}

define i16 @atomic_huge_cmpxchg(ptr addrspace(4) %p, i16 %expected,
                                i16 %desired) #0 {
  %pair = cmpxchg ptr addrspace(4) %p, i16 %expected, i16 %desired seq_cst seq_cst
  %old = extractvalue { i16, i1 } %pair, 0
  ret i16 %old
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
