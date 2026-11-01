; RUN: llc -mtriple=m68k-unknown-linux-gnu < %s | FileCheck %s

declare void @llvm.trap()
declare void @llvm.debugtrap()

define void @trap() {
; CHECK-LABEL: trap:
; CHECK: illegal
  call void @llvm.trap()
  unreachable
}

define void @debugtrap() {
; CHECK-LABEL: debugtrap:
; CHECK: illegal
  call void @llvm.debugtrap()
  ret void
}
