; RUN: llc -verify-machineinstrs < %s | FileCheck %s
; Legacy .code16 retains legal i32 values and the ordinary 32-bit ABI.
; CHECK: .code16
; CHECK-LABEL: pick:
; CHECK: {{cmp|sub}}l
; CHECK: retl
; CHECK-LABEL: overflow:
; CHECK: addl
; CHECK: setb
; CHECK: retl

target triple = "i386-unknown-linux-code16"
define i32 @pick(i32 %a, i32 %b) {
 %c = icmp slt i32 %a, %b
 %r = select i1 %c, i32 %a, i32 %b
 ret i32 %r
}
declare {i32, i1} @llvm.uadd.with.overflow.i32(i32, i32)
define i1 @overflow(i32 %a, i32 %b) {
 %r = call {i32, i1} @llvm.uadd.with.overflow.i32(i32 %a, i32 %b)
 %o = extractvalue {i32, i1} %r, 1
 ret i1 %o
}

; CHECK-LABEL: identity:
; CHECK: movl 4(%esp), %eax
; CHECK: retl
define i32 @identity(i32 %arg) {
 ret i32 %arg
}

; Taking a local address must retain the 32-bit pointer type as well.
; CHECK-LABEL: local_address:
; CHECK: leal
; CHECK: calll consume
; CHECK: retl
declare void @consume(ptr)
define void @local_address() {
 %local = alloca i32, align 4
 call void @consume(ptr %local)
 ret void
}
