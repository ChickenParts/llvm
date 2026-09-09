; RUN: split-file %s %t
; RUN: not llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=compact -O0 \
; RUN:   < %t/default-far-load.ll -o /dev/null 2>&1 | \
; RUN:   FileCheck %s --check-prefix=DEFAULT-FAR
; RUN: not llc -mtriple=ia16-none-elf -mcpu=8086 -O0 \
; RUN:   < %t/huge-store.ll -o /dev/null 2>&1 | \
; RUN:   FileCheck %s --check-prefix=HUGE
; RUN: not llc -mtriple=ia16-none-elf -mcpu=8086 -O0 \
; RUN:   < %t/huge-rmw.ll -o /dev/null 2>&1 | \
; RUN:   FileCheck %s --check-prefix=HUGE
; RUN: not llc -mtriple=ia16-none-elf -mcpu=8086 -O0 \
; RUN:   < %t/huge-cmpxchg.ll -o /dev/null 2>&1 | \
; RUN:   FileCheck %s --check-prefix=HUGE
;
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=small -O0 \
; RUN:   < %t/default-far-load.ll -o /dev/null
; RUN: not llc -mtriple=ia16-none-elf -mcpu=8086 -O2 \
; RUN:   < %t/far-rmw.ll -o /dev/null 2>&1 | \
; RUN:   FileCheck %s --check-prefix=DEFAULT-FAR
;
; The explicit ABI selects AS0 width; the same load is legal with near AS0.
; There is no atomic segmented-memory ABI yet. Reject every operation
; deliberately instead of silently emitting non-atomic accesses or reaching
; SelectionDAG with an illegal packed pointer.
;
; DEFAULT-FAR: atomic access through an IA-16 segmented data pointer is not supported
; HUGE: atomic access through an IA-16 huge pointer is not supported

;--- default-far-load.ll
target datalayout = "e-m:e-A2-p:32:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-none-elf"

define i16 @atomic_default_far_load(ptr %p) #0 {
  %value = load atomic i16, ptr %p seq_cst, align 2
  ret i16 %value
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }

;--- huge-store.ll
target datalayout = "e-m:e-A2-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-none-elf"

define void @atomic_huge_store(ptr addrspace(4) %p, i16 %value) #0 {
  store atomic i16 %value, ptr addrspace(4) %p seq_cst, align 2
  ret void
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }

;--- huge-rmw.ll
target datalayout = "e-m:e-A2-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-none-elf"

define i16 @atomic_huge_rmw(ptr addrspace(4) %p, i16 %value) #0 {
  %old = atomicrmw add ptr addrspace(4) %p, i16 %value seq_cst
  ret i16 %old
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }

;--- huge-cmpxchg.ll
target datalayout = "e-m:e-A2-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-none-elf"

define i16 @atomic_huge_cmpxchg(ptr addrspace(4) %p, i16 %expected,
                                i16 %desired) #0 {
  %pair = cmpxchg ptr addrspace(4) %p, i16 %expected, i16 %desired seq_cst seq_cst
  %old = extractvalue { i16, i1 } %pair, 0
  ret i16 %old
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }

;--- far-rmw.ll
target triple = "ia16-none-elf"

define i16 @atomic_far_rmw(ptr addrspace(3) %p, i16 %value) {
  %old = atomicrmw add ptr addrspace(3) %p, i16 %value seq_cst
  ret i16 %old
}
