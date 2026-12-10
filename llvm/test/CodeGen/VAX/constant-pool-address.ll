; RUN: llc -mtriple=vax-unknown-chickenos -O2 -verify-machineinstrs < %s | FileCheck %s

declare i32 @llvm.cttz.i32(i32, i1 immarg)

define i32 @ctz(i32 %x) {
; CHECK: [[TABLE:\.LCPI[0-9_]+]]:
; CHECK-LABEL: ctz:
; CHECK-NOT: addl3 .LCPI
; CHECK: movab [[TABLE]],
; CHECK: movzbl
  %count = call i32 @llvm.cttz.i32(i32 %x, i1 true)
  ret i32 %count
}
