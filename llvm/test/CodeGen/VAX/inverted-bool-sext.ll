; RUN: llc -mtriple=vax-unknown-none -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-none -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-none -O2 -verify-machineinstrs < %s | FileCheck %s

define fastcc i32 @inverted_bool_mask(i1 %x) {
; CHECK-LABEL: inverted_bool_mask:
; CHECK: ret
  %inv = xor i1 %x, true
  %mask = sext i1 %inv to i32
  ret i32 %mask
}
