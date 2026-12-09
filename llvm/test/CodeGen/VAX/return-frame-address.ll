; RUN: llc -mtriple=vax-unknown-chickenos -verify-machineinstrs < %s | FileCheck %s

declare ptr @llvm.returnaddress(i32 immarg)
declare ptr @llvm.frameaddress.p0(i32 immarg)

define ptr @return_address() {
; CHECK-LABEL: return_address:
; CHECK:       insv %fp, $0, $32, %[[THIS:r[0-9]+]]
; CHECK-NEXT:  movl 16(%[[THIS]]), %r0
; CHECK-NEXT:  ret
  %address = call ptr @llvm.returnaddress(i32 0)
  ret ptr %address
}

define ptr @outer_return_address() {
; CHECK-LABEL: outer_return_address:
; CHECK:       insv %fp, $0, $32, %[[INNER:r[0-9]+]]
; CHECK-NEXT:  movl 12(%[[INNER]]), %[[FRAME:r[0-9]+]]
; CHECK:       movl 16(%[[FRAME]]), %r0
; CHECK-NEXT:  ret
  %address = call ptr @llvm.returnaddress(i32 1)
  ret ptr %address
}

define ptr @outer_frame_address() {
; CHECK-LABEL: outer_frame_address:
; CHECK:       insv %fp, $0, $32, %[[CURRENT:r[0-9]+]]
; CHECK-NEXT:  movl 12(%[[CURRENT]]), %r0
; CHECK-NEXT:  ret
  %address = call ptr @llvm.frameaddress.p0(i32 1)
  ret ptr %address
}
