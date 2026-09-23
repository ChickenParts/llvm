; RUN: llc -mtriple=vax-unknown-elf -asm-verbose=false -verify-machineinstrs < %s | FileCheck %s

; Comparisons lower to cmpl + conditional branches.

define i32 @cmp_lt(i32 %a, i32 %b) {
; CHECK-LABEL: cmp_lt:
; CHECK: cmpl
; CHECK: bgeq
; CHECK: jmp
entry:
  %c = icmp slt i32 %a, %b
  %r = zext i1 %c to i32
  ret i32 %r
}

define i32 @cmp_eq(i32 %a, i32 %b) {
; CHECK-LABEL: cmp_eq:
; CHECK: cmpl
; CHECK: bneq
; CHECK: jmp
entry:
  %c = icmp eq i32 %a, %b
  %r = zext i1 %c to i32
  ret i32 %r
}

define i32 @cmp_ult(i32 %a, i32 %b) {
; CHECK-LABEL: cmp_ult:
; CHECK: cmpl
; CHECK: bcc
; CHECK: jmp
entry:
  %c = icmp ult i32 %a, %b
  %r = zext i1 %c to i32
  ret i32 %r
}

define i32 @branchy(i32 %a) {
; CHECK-LABEL: branchy:
; CHECK: movl $11, [[LIMIT:%r[0-9]+]]
; CHECK: cmpl %r0, [[LIMIT]]
; CHECK: bgeq
; CHECK: jmp
entry:
  %c = icmp sgt i32 %a, 10
  br i1 %c, label %yes, label %no
yes:
  ret i32 1
no:
  ret i32 0
}
