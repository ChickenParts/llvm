; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+native-fpu -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=m68k-apple-nextstep -mcpu=M68040 -mattr=+native-fpu -verify-machineinstrs < %s | FileCheck %s
;
; The caller's A4 must be saved before it is assigned as the base pointer.
; All saves in a realigned frame need fixed A6-relative locations for CFI.
; CHECK-LABEL: dynamic:
; CHECK: link.w %a6
; CHECK: movem.l {{.*}}%a4, ({{-?[0-9]+}},%a6)
; CHECK: .cfi_offset %d2, -20
; CHECK: .cfi_offset %d3, -16
; CHECK: .cfi_offset %a4, -12
; CHECK: fmove.x %fp2, ({{-?[0-9]+}},%a6)
; CHECK: .cfi_offset %fp2, -32
; CHECK: move.l %sp, %a4
; CHECK: movem.l ({{-?[0-9]+}},%a6), {{.*}}%a4
; CHECK: fmove.x ({{-?[0-9]+}},%a6), %fp2
; CHECK: unlk %a6
;
; CHECK-LABEL: fixed:
; CHECK: link.w %a6
; CHECK: movem.l {{.*}}%d2, ({{-?[0-9]+}},%a6)
; CHECK: .cfi_offset %d2, -12
; CHECK: fmove.x %fp2, ({{-?[0-9]+}},%a6)
; CHECK: .cfi_offset %fp2, -24
; CHECK: movem.l ({{-?[0-9]+}},%a6), {{.*}}%d2
; CHECK: fmove.x ({{-?[0-9]+}},%a6), %fp2

define i32 @dynamic(i32 %n) uwtable {
  call void asm sideeffect "", "~{d2},~{d3},~{fp2}"()
  %p = alloca i8, i32 %n, align 128
  %v = ptrtoint ptr %p to i32
  ret i32 %v
}

define void @fixed() uwtable {
  %p = alloca [128 x i8], align 128
  call void asm sideeffect "", "r,~{d2},~{fp2}"(ptr %p)
  ret void
}
