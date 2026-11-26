; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -enable-ipra -x86-ia16-internal-call-conv -verify-machineinstrs < %s | FileCheck %s --check-prefix=IPRA

target triple = "ia16-pc-msdos"

@table = internal global [16 x i16] zeroinitializer, align 2

; This local, nonrecursive FastCC function is reachable from an interrupt
; handler. The private-call proof must leave it with the old ABI, and IPRA's
; no-CSR path must preserve that ABI as well.
define internal fastcc i16 @interrupt_helper(i16 %n) noinline norecurse {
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

define x86_intrcc void @interrupt_root() {
  %ignored = call fastcc i16 @interrupt_helper(i16 1)
  ret void
}

; IPRA-LABEL: interrupt_helper:
; IPRA:       pushw %bx
; IPRA:       pushw %cx
; IPRA:       retw
; IPRA-LABEL: interrupt_root:
; IPRA:       callw interrupt_helper
; IPRA:       iretw
