; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner -verify-machineinstrs -filetype=obj %s -o %t.o
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner %s -o - | FileCheck %s
;
; The X86 outliner's call/frame model is currently x86-64-only. Explicitly
; enabling the pass must not create CALL64/RET64 in 8086 functions.
; CHECK-LABEL: f:
; CHECK-NOT: callq
; CHECK-NOT: retq
; CHECK-NOT: OUTLINED_FUNCTION
; CHECK: retw

@x = global i16 0

define void @f() minsize {
  %a0 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a1 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a2 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a3 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a4 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a5 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a6 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a7 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a8 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a9 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a10 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a11 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a12 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a13 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a14 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a15 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a16 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  %a17 = load volatile i16, ptr @x
  store volatile i16 5, ptr @x
  ret void
}
