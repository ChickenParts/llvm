; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 < %s | FileCheck %s
; CHECK: .cfi_def_cfa_offset 24
; CHECK: jsr callee
; CHECK-NEXT: .cfi_adjust_cfa_offset -4
; CHECK: suba.l #4, %sp
; CHECK: .cfi_adjust_cfa_offset 4
; CHECK: adda.l #20, %sp
; CHECK: .cfi_adjust_cfa_offset -20
; CHECK-NEXT: rts

declare void @callee(ptr sret([4 x i32]))
define void @caller() uwtable {
  %p = alloca [4 x i32], align 4
  call void @callee(ptr sret([4 x i32]) %p)
  ret void
}
