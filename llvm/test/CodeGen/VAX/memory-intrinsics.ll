; RUN: llc -mtriple=vax-none-elf -asm-verbose=false -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-none-elf -asm-verbose=false -verify-machineinstrs -filetype=obj %s -o %t.o

; Large align-1 memory intrinsics cannot expand inline and must lower to
; runtime calls. Previously they crashed VAX DAG selection with
; "basic_string: construction from null is not valid" because no
; MEMCPY/MEMMOVE/MEMSET runtime symbols were configured.

declare void @llvm.memcpy.p0.p0.i32(ptr noalias nocapture writeonly, ptr noalias nocapture readonly, i32, i1 immarg)
declare void @llvm.memmove.p0.p0.i32(ptr nocapture writeonly, ptr nocapture readonly, i32, i1 immarg)
declare void @llvm.memset.p0.i32(ptr noalias nocapture writeonly, i8, i32, i1 immarg)

define void @copy32(ptr %dst, ptr %src) {
; CHECK-LABEL: copy32:
; CHECK: calls{{.*}}memcpy
entry:
  call void @llvm.memcpy.p0.p0.i32(ptr align 1 %dst, ptr align 1 %src, i32 32, i1 false)
  ret void
}

define void @move32(ptr %dst, ptr %src) {
; CHECK-LABEL: move32:
; CHECK: calls{{.*}}memmove
entry:
  call void @llvm.memmove.p0.p0.i32(ptr align 1 %dst, ptr align 1 %src, i32 32, i1 false)
  ret void
}

define void @fill32(ptr %dst) {
; CHECK-LABEL: fill32:
; CHECK: calls{{.*}}memset
entry:
  call void @llvm.memset.p0.i32(ptr align 1 %dst, i8 0, i32 32, i1 false)
  ret void
}
