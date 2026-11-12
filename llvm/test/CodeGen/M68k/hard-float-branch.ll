; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -filetype=obj -o %t.o < %s

declare void @less()
declare void @other()
define void @ordered_less_branch(double %a, double %b) {
; CHECK-LABEL: ordered_less_branch:
; CHECK: fcmp.x
; CHECK: fb{{olt|uge}}.l
  %r = fcmp olt double %a, %b
  br i1 %r, label %yes, label %no
 yes:
  call void @less()
  ret void
 no:
  call void @other()
  ret void
}
