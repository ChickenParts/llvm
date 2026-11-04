; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O1 < %s | FileCheck %s

declare x86_pascal16cc void @sink(i16, i32, i64, i16)

define void @caller() {
; CHECK-LABEL: caller:
; CHECK: movw $1, %[[A:[a-z]+]]
; CHECK: pushw %[[A]]
; CHECK: movw $30600, %[[HI:[a-z]+]]
; CHECK: pushw %[[HI]]
; CHECK: movw $-26198, %[[LO:[a-z]+]]
; CHECK: pushw %[[LO]]
; CHECK: movw $4386, %[[P3:[a-z]+]]
; CHECK: pushw %[[P3]]
; CHECK: movw $13124, %[[P2:[a-z]+]]
; CHECK: pushw %[[P2]]
; CHECK: movw $21862, %[[P1:[a-z]+]]
; CHECK: pushw %[[P1]]
; CHECK: movw $30601, %[[P0:[a-z]+]]
; CHECK: pushw %[[P0]]
; CHECK: movw $2, %[[LAST:[a-z]+]]
; CHECK: pushw %[[LAST]]
; CHECK: callw sink
  call x86_pascal16cc void @sink(i16 1, i32 2005440938, i64 1234605616436508553, i16 2)
  ret void
}

define x86_pascal16cc i16 @callee(i16 %a, i32 %b, i16 %c) {
; CHECK-LABEL: callee:
; CHECK: movw 6(%bp), %ax
; CHECK: retw $8
  %lo = trunc i32 %b to i16
  ret i16 %lo
}

declare x86_pascal16cc void @aggregate_sink(i16, { i16, i16 }, i16)
define void @aggregate_caller() {
; CHECK-LABEL: aggregate_caller:
; CHECK: movw $13124, %[[AGHI:[a-z]+]]
; CHECK: pushw %[[AGHI]]
; CHECK: movw $4386, %[[AGLO:[a-z]+]]
; CHECK: pushw %[[AGLO]]
; CHECK: callw aggregate_sink
  call x86_pascal16cc void @aggregate_sink(i16 1, { i16, i16 } { i16 4386, i16 13124 }, i16 2)
  ret void
}

define x86_pascal16cc i16 @aggregate_callee(i16 %a, { i16, i16 } %b, i16 %c) {
; CHECK-LABEL: aggregate_callee:
; CHECK: movw 6(%bp), %ax
; CHECK: retw $8
  %v = extractvalue { i16, i16 } %b, 0
  ret i16 %v
}

declare x86_pascal16cc void @float_sink(i16, float, i16)
define void @float_caller() {
; CHECK-LABEL: float_caller:
; CHECK: movw $16256, %[[FLOAT:[a-z]+]]
; CHECK: pushw %[[FLOAT]]
; CHECK: xorw %[[ZERO:[a-z]+]], %[[ZERO]]
; CHECK: pushw %[[ZERO]]
; CHECK: callw float_sink
  call x86_pascal16cc void @float_sink(i16 1, float 1.000000e+00, i16 2)
  ret void
}
