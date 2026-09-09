; RUN: llc -mtriple=i386-unknown-linux-gnu -O0 -verify-machineinstrs < %s | FileCheck %s
;
; Ordinary i386 uses 32-bit addresses. IA-16's word-sized
; aggregate return and frame-index repairs must not change that ABI.

%pair = type { i32, i32 }
define void @result(ptr sret(%pair) %p) {
  ret void
}

; CHECK-LABEL: result:
; CHECK: movl 4(%esp), %eax
; CHECK: retl

define i32 @stack_index(i32 %index) {
  %array = alloca [8 x i32], align 4
  %ptr = getelementptr [8 x i32], ptr %array, i32 0, i32 %index
  %v = load volatile i32, ptr %ptr, align 4
  ret i32 %v
}

; CHECK-LABEL: stack_index:
; CHECK: movl (%esp,%eax,4), %eax
; CHECK: retl
