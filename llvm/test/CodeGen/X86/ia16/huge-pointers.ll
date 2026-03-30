; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 < %s | FileCheck %s

; ==========================================================================
; Huge pointers (AS4): 32-bit segment:offset, normalized representation.
;
; MVP limitation: arithmetic and comparison are identical to far pointers
; (plain 32-bit integer ops). No automatic normalization is performed.
; This is correct only when huge pointers are already normalized.
;
; Direct load/store through AS4 pointers is not yet supported; use
; llvm.x86.far.load/store intrinsics with seg:off split for now.
; ==========================================================================

; Test addrspacecast near (AS0/i16) -> huge (AS4/i32).
; Should read DS and build a 32-bit seg:off pair.
define ptr addrspace(4) @near_to_huge(ptr %ptr) #0 {
; CHECK-LABEL: near_to_huge:
; CHECK: movw %ds, %{{[a-z]+}}
  %huge = addrspacecast ptr %ptr to ptr addrspace(4)
  ret ptr addrspace(4) %huge
}

; Test addrspacecast huge (AS4/i32) -> near (AS0/i16).
; Should extract low 16 bits (offset) and discard segment.
define ptr @huge_to_near(ptr addrspace(4) %huge) #0 {
; CHECK-LABEL: huge_to_near:
; CHECK: retw
  %near = addrspacecast ptr addrspace(4) %huge to ptr
  ret ptr %near
}

; Test huge pointer increment (MVP: plain 32-bit add, no normalization).
define ptr addrspace(4) @huge_add(ptr addrspace(4) %p, i32 %off) #0 {
; CHECK-LABEL: huge_add:
; CHECK: addw
  %int = ptrtoint ptr addrspace(4) %p to i32
  %added = add i32 %int, %off
  %result = inttoptr i32 %added to ptr addrspace(4)
  ret ptr addrspace(4) %result
}

; Test huge pointer comparison (MVP: plain 32-bit compare).
define i1 @huge_cmp(ptr addrspace(4) %a, ptr addrspace(4) %b) #0 {
; CHECK-LABEL: huge_cmp:
; CHECK: retw
  %result = icmp eq ptr addrspace(4) %a, %b
  ret i1 %result
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
