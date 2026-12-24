; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68000 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68020 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=m68k-unknown-linux-gnu -mcpu=M68040 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=m68k-unknown-linux-gnu -mcpu=M68060 -verify-machineinstrs < %s | FileCheck %s

; The high half of a 32-bit product has no dedicated runtime libcall.
; Use the word multiply expansion, including for CPUs with scalar MUL.L.

define i32 @unsigned_high(i32 %a, i32 %b) {
; CHECK-LABEL: {{_?}}unsigned_high:
; CHECK: mulu
; CHECK: rts
  %r = call i32 @llvm.umulh.i32(i32 %a, i32 %b)
  ret i32 %r
}

define i32 @signed_high(i32 %a, i32 %b) {
; CHECK-LABEL: {{_?}}signed_high:
; CHECK: mul
; CHECK: rts
  %r = call i32 @llvm.smulh.i32(i32 %a, i32 %b)
  ret i32 %r
}

declare i32 @llvm.umulh.i32(i32, i32)
declare i32 @llvm.smulh.i32(i32, i32)
