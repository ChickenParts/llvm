; RUN: llc -mtriple=m68k-next-nextstep < %s | FileCheck %s --check-prefix=NEXT
; RUN: llc -mtriple=m68k-unknown-linux-gnu < %s | FileCheck %s --check-prefix=LINUX
;
; The archived NeXT compiler passes memory-mode result storage in A1. Explicit
; arguments remain on the stack and the callee does not pop a hidden pointer.
%S = type { i32, i32, i32 }
declare void @callee(ptr sret(%S), i32, i32)
define void @caller(ptr %out) {
; NEXT-LABEL: _caller:
; NEXT: move.l {{.*}}, %a1
; NEXT: jsr {{.*}}callee
; LINUX-LABEL: caller:
; LINUX: jsr {{.*}}callee
  call void @callee(ptr sret(%S) %out, i32 11, i32 22)
  ret void
}
define void @result(ptr sret(%S) %out, i32 %x) {
; NEXT-LABEL: _result:
; NEXT: move.l {{.*}}, (%a1)
; NEXT-NOT: adda.l #4, %sp
; NEXT: rts
; LINUX-LABEL: result:
; LINUX: move.l (4,%sp), %a0
  store i32 %x, ptr %out
  ret void
}

declare void @nested_callee(ptr sret(%S), ptr nest, i32)
define void @nested_caller(ptr %out, ptr %chain) {
; NEXT-LABEL: _nested_caller:
; NEXT-DAG: move.l {{.*}}, %a0
; NEXT-DAG: move.l {{.*}}, %a1
; NEXT: jsr {{.*}}nested_callee
  call void @nested_callee(ptr sret(%S) %out, ptr nest %chain, i32 7)
  ret void
}

declare void @variadic(ptr sret(%S), i32, ...)
define void @variadic_caller(ptr %out) {
; NEXT-LABEL: _variadic_caller:
; NEXT: move.l {{.*}}, %a1
; NEXT: jsr {{.*}}variadic
  call void (ptr, i32, ...) @variadic(ptr sret(%S) %out, i32 7, i32 9)
  ret void
}
