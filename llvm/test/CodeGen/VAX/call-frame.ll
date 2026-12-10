; RUN: llc -mtriple=vax -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax -filetype=obj < %s -o %t.o
; RUN: llvm-nm --undefined-only %t.o | FileCheck %s --check-prefix=UNDEF

; UNDEF-NOT: U %
; UNDEF: U callee
; UNDEF: U noargs
; UNDEF-NOT: U %

declare i32 @callee(i32,i32)
define i32 @direct(i32 %a,i32 %b) {
; CHECK-LABEL: direct:
; CHECK: subl2 $8, %sp
; CHECK-DAG: movl {{%r[0-9]+}}, 4(%sp)
; CHECK-DAG: movl {{%r[0-9]+}}, 0(%sp)
; CHECK: calls $2, callee
; CHECK-NEXT: ret
 %v=call i32 @callee(i32 %a,i32 %b)
 ret i32 %v
}
define i32 @preserve(i32 %a,i32 %b) {
; CHECK-LABEL: preserve:
; CHECK: .short 64
; CHECK: movl 4(%ap), %r6
; CHECK: calls $2, callee
; CHECK: addl3 %r6, %r0, %r0
; CHECK: ret
 %v=call i32 @callee(i32 %a,i32 %b)
 %r=add i32 %a,%v
 ret i32 %r
}
define i32 @indirect(ptr %f,i32 %a,i32 %b) {
; CHECK-LABEL: indirect:
; CHECK: calls $2, (%r0)
; CHECK-NEXT: ret
 %v=call i32 %f(i32 %a,i32 %b)
 ret i32 %v
}
define i32 @twice(i32 %a,i32 %b) {
; CHECK-LABEL: twice:
; CHECK: subl2 $8, %sp
; CHECK: calls $2, callee
; CHECK-NEXT: subl2 $8, %sp
; CHECK: calls $2, callee
; CHECK: ret
 %v=call i32 @callee(i32 %a,i32 %b)
 %r=call i32 @callee(i32 %v,i32 %a)
 ret i32 %r
}

declare i32 @noargs()
define i32 @zero_args() {
; CHECK-LABEL: zero_args:
; CHECK-NOT: subl2
; CHECK: calls $0, noargs
; CHECK-NEXT: ret
  %r = call i32 @noargs()
  ret i32 %r
}

define i32 @local_after_call(i32 %a, i32 %b) {
; CHECK-LABEL: local_after_call:
; CHECK: movl {{%r[0-9]+}}, -{{[0-9]+}}(%fp)
; CHECK: calls $2, callee
; CHECK: movl -{{[0-9]+}}(%fp),
; CHECK: ret
  %slot = alloca i32, align 4
  %v = add i32 %a, 3
  store volatile i32 %v, ptr %slot, align 4
  %ignored = call i32 @callee(i32 %a, i32 %b)
  %r = load volatile i32, ptr %slot, align 4
  ret i32 %r
}
