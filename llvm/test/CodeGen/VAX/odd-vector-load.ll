; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs %s -o - | FileCheck %s

; SROA can generate this exact-size load/store without any source vector type.
define void @copy_tail(ptr %dst, ptr %src) {
  %tail = load <9 x i8>, ptr %src, align 1
  store <9 x i8> %tail, ptr %dst, align 1
  ret void
}
; CHECK-LABEL: copy_tail:
; CHECK: movb
; CHECK: ret
