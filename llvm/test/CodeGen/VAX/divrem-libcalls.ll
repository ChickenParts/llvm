; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs -filetype=obj < %s -o %t

define i64 @sdiv64(i64 %a, i64 %b) {
; CHECK-LABEL: sdiv64:
; CHECK: calls{{[[:space:]]+}}$4, __divdi3
  %v = sdiv i64 %a, %b
  ret i64 %v
}

define i64 @udiv64(i64 %a, i64 %b) {
; CHECK-LABEL: udiv64:
; CHECK: calls{{[[:space:]]+}}$4, __udivdi3
  %v = udiv i64 %a, %b
  ret i64 %v
}

define i64 @srem64(i64 %a, i64 %b) {
; CHECK-LABEL: srem64:
; CHECK: calls{{[[:space:]]+}}$4, __moddi3
  %v = srem i64 %a, %b
  ret i64 %v
}

define i64 @urem64(i64 %a, i64 %b) {
; CHECK-LABEL: urem64:
; CHECK: calls{{[[:space:]]+}}$4, __umoddi3
  %v = urem i64 %a, %b
  ret i64 %v
}

