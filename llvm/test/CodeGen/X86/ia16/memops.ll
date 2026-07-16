; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 < %s | FileCheck %s

; Memcpy expansion on IA-16 must use word operations rather than selecting the
; generic x86 i32 memory type and introducing 32-bit registers/prefixes.

; CHECK-NOT: %eax
; CHECK-NOT: %ebx
; CHECK-NOT: %ecx
; CHECK-NOT: %edx
; CHECK-NOT: %esi
; CHECK-NOT: %edi
; CHECK-NOT: %ebp
; CHECK-NOT: %esp
; CHECK-NOT: movl
; CHECK-NOT: addr32

; CHECK-LABEL: copy_six:
; CHECK: movw
; CHECK: movw
; CHECK: movw
; CHECK: retw

declare void @llvm.memcpy.p0.p0.i64(ptr nocapture writeonly, ptr nocapture readonly, i64, i1 immarg)

define void @copy_six(ptr %dst, ptr %src) {
entry:
  call void @llvm.memcpy.p0.p0.i64(ptr align 2 %dst, ptr align 2 %src,
                                   i64 6, i1 false)
  ret void
}
