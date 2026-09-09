; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s | FileCheck %s
; IA-16 must not use the 32-bit REP sequence (or copy i16 into ECX/EDI).
; The target-independent expansion uses stores or the target's legal libcall.
; CHECK-NOT: %ecx
; CHECK-NOT: %edi
; CHECK-LABEL: clear:
; CHECK-NOT: %ecx
; CHECK-NOT: %edi
; CHECK-LABEL: copy:
; CHECK-NOT: %ecx
; CHECK-NOT: %esi
; CHECK-NOT: %edi
; CHECK: ret

target triple = "ia16-pc-msdos"
declare void @llvm.memset.p0.i16(ptr, i8, i16, i1 immarg)
declare void @llvm.memcpy.p0.p0.i16(ptr, ptr, i16, i1 immarg)
define void @clear(ptr %p) minsize {
  call void @llvm.memset.p0.i16(ptr %p, i8 0, i16 216, i1 false)
  ret void
}
define void @copy(ptr %p, ptr %q) minsize {
  call void @llvm.memcpy.p0.p0.i16(ptr %p, ptr %q, i16 216, i1 false)
  ret void
}
