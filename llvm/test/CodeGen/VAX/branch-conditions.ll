; RUN: llc -mtriple=vax -verify-machineinstrs < %s | FileCheck %s

define i32 @branch_eq(i32 %a, i32 %b) {
; CHECK-LABEL: branch_eq:
; CHECK: cmpl
; CHECK: beql
; CHECK: jmp
; CHECK: ret
  %c = icmp eq i32 %a, %b
  br i1 %c, label %yes, label %no
yes:
  ret i32 41
no:
  ret i32 73
}

define i32 @branch_ne(i32 %a, i32 %b) {
; CHECK-LABEL: branch_ne:
; CHECK: cmpl
; CHECK: bneq
; CHECK: jmp
; CHECK: ret
  %c = icmp ne i32 %a, %b
  br i1 %c, label %yes, label %no
yes:
  ret i32 41
no:
  ret i32 73
}

define i32 @branch_slt(i32 %a, i32 %b) {
; CHECK-LABEL: branch_slt:
; CHECK: cmpl
; CHECK: blss
; CHECK: jmp
; CHECK: ret
  %c = icmp slt i32 %a, %b
  br i1 %c, label %yes, label %no
yes:
  ret i32 41
no:
  ret i32 73
}

define i32 @branch_sle(i32 %a, i32 %b) {
; CHECK-LABEL: branch_sle:
; CHECK: cmpl
; CHECK: bleq
; CHECK: jmp
; CHECK: ret
  %c = icmp sle i32 %a, %b
  br i1 %c, label %yes, label %no
yes:
  ret i32 41
no:
  ret i32 73
}

define i32 @branch_sgt(i32 %a, i32 %b) {
; CHECK-LABEL: branch_sgt:
; CHECK: cmpl
; CHECK: bgtr
; CHECK: jmp
; CHECK: ret
  %c = icmp sgt i32 %a, %b
  br i1 %c, label %yes, label %no
yes:
  ret i32 41
no:
  ret i32 73
}

define i32 @branch_sge(i32 %a, i32 %b) {
; CHECK-LABEL: branch_sge:
; CHECK: cmpl
; CHECK: bgeq
; CHECK: jmp
; CHECK: ret
  %c = icmp sge i32 %a, %b
  br i1 %c, label %yes, label %no
yes:
  ret i32 41
no:
  ret i32 73
}

define i32 @branch_ult(i32 %a, i32 %b) {
; CHECK-LABEL: branch_ult:
; CHECK: cmpl
; CHECK: blssu
; CHECK: jmp
; CHECK: ret
  %c = icmp ult i32 %a, %b
  br i1 %c, label %yes, label %no
yes:
  ret i32 41
no:
  ret i32 73
}

define i32 @branch_ule(i32 %a, i32 %b) {
; CHECK-LABEL: branch_ule:
; CHECK: cmpl
; CHECK: bcc
; CHECK: jmp
; CHECK: ret
  %c = icmp ule i32 %a, %b
  br i1 %c, label %yes, label %no
yes:
  ret i32 41
no:
  ret i32 73
}

define i32 @branch_ugt(i32 %a, i32 %b) {
; CHECK-LABEL: branch_ugt:
; CHECK: cmpl
; CHECK: blssu
; CHECK: jmp
; CHECK: ret
  %c = icmp ugt i32 %a, %b
  br i1 %c, label %yes, label %no
yes:
  ret i32 41
no:
  ret i32 73
}

define i32 @branch_uge(i32 %a, i32 %b) {
; CHECK-LABEL: branch_uge:
; CHECK: cmpl
; CHECK: bcc
; CHECK: jmp
; CHECK: ret
  %c = icmp uge i32 %a, %b
  br i1 %c, label %yes, label %no
yes:
  ret i32 41
no:
  ret i32 73
}
