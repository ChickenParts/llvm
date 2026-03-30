; RUN: llc -mtriple=ia16 -mcpu=8086 -O1 < %s | FileCheck %s

declare void @llvm.x86.int(i8 immarg)
declare void @llvm.x86.cli()
declare void @llvm.x86.sti()
declare void @llvm.x86.hlt()

define void @test_int21() {
  call void @llvm.x86.int(i8 33)
  ret void
}
; CHECK-LABEL: test_int21:
; CHECK: int $33

define void @test_int10() {
  call void @llvm.x86.int(i8 16)
  ret void
}
; CHECK-LABEL: test_int10:
; CHECK: int $16

define void @test_cli_sti() {
  call void @llvm.x86.cli()
  call void @llvm.x86.sti()
  ret void
}
; CHECK-LABEL: test_cli_sti:
; CHECK: cli
; CHECK: sti

define void @test_hlt() {
  call void @llvm.x86.hlt()
  ret void
}
; CHECK-LABEL: test_hlt:
; CHECK: hlt
