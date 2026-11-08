; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O2 -verify-machineinstrs < %s | FileCheck %s
; The cold return has no frame while the other path calls a helper and restores
; saved registers. Both paths must leave the carry-setting NEG next to only
; flag-preserving epilogue instructions.
declare i16 @shrink_helper(i16)
define x86_watcallcc i1 @shrink_cf(i16 %v) #0 {
; CHECK-LABEL: shrink_cf:
; CHECK: callw shrink_helper
; CHECK: negw
; CHECK-NOT: {{addw|subw|cmpw|xorw|andw|orw}}
; CHECK: retw
; CHECK: negw
; CHECK-NOT: {{addw|subw|cmpw|xorw|andw|orw}}
; CHECK: retw
  %test = icmp eq i16 %v, 0
  br i1 %test, label %a, label %b

a:
  ret i1 false
b:
  %n = call i16 @shrink_helper(i16 %v)
  %c = icmp ne i16 %n, 0
  ret i1 %c
}
attributes #0 = { "watcom_value_cf"="bool" }
