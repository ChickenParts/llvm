; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -x86-ia16-internal-call-conv < %s | FileCheck %s --check-prefix=EXTERNAL
; RUN: opt -passes=internalize -internalize-public-api-list=api -S < %s | llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -x86-ia16-internal-call-conv | FileCheck %s --check-prefix=LTO

@table = global [16 x i16] zeroinitializer, align 2

; This helper starts with external linkage. Only the internalize pass in the
; second RUN makes it eligible, matching the boundary available to LTO codegen.
define fastcc i16 @sum(i16 %n) {
entry:
  br label %loop

loop:
  %i = phi i16 [ 0, %entry ], [ %next, %body ]
  %acc = phi i16 [ 0, %entry ], [ %sum, %body ]
  %done = icmp eq i16 %i, %n
  br i1 %done, label %exit, label %body

body:
  %ptr = getelementptr [16 x i16], ptr @table, i16 0, i16 %i
  %value = load i16, ptr %ptr, align 2
  %sum = add i16 %acc, %value
  %next = add i16 %i, 1
  br label %loop

exit:
  ret i16 %acc
}

define x86_watcallcc i16 @api(i16 %n) {
  %result = call fastcc i16 @sum(i16 %n)
  ret i16 %result
}

; The public helper keeps the old fastcc saves before internalization.
; EXTERNAL-LABEL: sum:
; EXTERNAL:       pushw %bx
; EXTERNAL:       pushw %cx
; EXTERNAL:       retw
; LTO-LABEL: sum:
; LTO-NOT:       pushw %bx
; LTO-NOT:       pushw %cx
; LTO:           retw
; LTO-LABEL: api:
; LTO:           callw sum
