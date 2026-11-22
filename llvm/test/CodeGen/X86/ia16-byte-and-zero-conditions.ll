; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -verify-machineinstrs %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -verify-machineinstrs -filetype=obj %s -o %t.o

define i1 @eq_zero(i16 %x) minsize {
  %c = icmp eq i16 %x, 0
  ret i1 %c
}
; CHECK-LABEL: eq_zero:
; CHECK: {{(negw|cmpw)}}
; CHECK: sbbw
; CHECK-NEXT: incw
; CHECK-NOT: je
; CHECK-NOT: jne
; CHECK: retw

define i16 @and_relation(i8 %drive, i8 %cur) minsize {
  %range = icmp ult i8 %drive, 3
  %equal = icmp eq i8 %drive, %cur
  %both = and i1 %range, %equal
  %result = select i1 %both, i16 1, i16 -1
  ret i16 %result
}
; CHECK-LABEL: and_relation:
; CHECK: movb 4(%bp), [[DRIVE:%[abcd][lh]]]
; CHECK: cmpb 6(%bp), [[DRIVE]]
; CHECK-NOT: orb
; CHECK-NOT: andb
; CHECK: cmpb $2, [[DRIVE]]
; CHECK: ja
; CHECK-NOT: orb
; CHECK-NOT: andb
; CHECK: retw

define i1 @byte_lt(i8 %x, i8 %y) minsize {
  %c = icmp ult i8 %x, %y
  ret i1 %c
}
; CHECK-LABEL: byte_lt:
; CHECK: cmpb
; CHECK-NOT: movb $0, %{{[abcd]}}h
; CHECK: sbbw
; CHECK: retw
