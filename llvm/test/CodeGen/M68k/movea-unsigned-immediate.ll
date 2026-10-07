; RUN: llc -O=1 -mtriple=m68k-next-nextstep -mcpu=M68040 < %s | FileCheck %s

; A positive 16-bit bit pattern above INT16_MAX cannot be materialized in an
; address register with MOVEA.W: the instruction sign-extends its immediate.
; This models the large NeXT device-structure offset that exposed the O1 boot
; failure.

target triple = "m68k-next-nextstep"

@device = internal global [53290 x i8] zeroinitializer, align 2

define void @init_txbuf() {
entry:
  %data = getelementptr i8, ptr @device, i32 51678
  %data.int = ptrtoint ptr %data to i32
  %aligned = and i32 %data.int, -16
  %buf.int = add i32 %aligned, 16
  %buf = inttoptr i32 %buf.int to ptr
  %field = getelementptr i8, ptr @device, i32 51674
  store ptr %buf, ptr %field, align 2
  ret void
}

; CHECK-LABEL: _init_txbuf:
; CHECK: move.l #51674, %a0
; CHECK-NOT: move.w #51674, %a0
