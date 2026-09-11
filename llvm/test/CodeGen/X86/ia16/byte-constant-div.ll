; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs -filetype=obj -o %t.o %s
; RUN: llc -mtriple=i386-unknown-linux-gnu -mcpu=haswell -O2 -verify-machineinstrs -o %t-i386.s %s
; RUN: llc -mtriple=x86_64-unknown-linux-gnu -mcpu=haswell -O2 -verify-machineinstrs -o %t-x64.s %s

; The byte multiply-high halves are AL and AH, not AX and DX. Check signed
; and unsigned constant division, including non-IA16 AH/REX constraints.
; CHECK-LABEL: s25:
; CHECK: imulb
; CHECK: %ah
; CHECK-LABEL: u25:
; CHECK: mulb
; CHECK: %ah
; CHECK-LABEL: s10:
; CHECK: imulb
; CHECK: %ah
; CHECK-LABEL: u10:
; CHECK: mulb
; CHECK: %ah

define i8 @s25(i8 %x) { %q = sdiv i8 %x, 25
 ret i8 %q }
define i8 @u25(i8 %x) { %q = udiv i8 %x, 25
 ret i8 %q }
define i8 @s10(i8 %x) { %q = sdiv i8 %x, 10
 ret i8 %q }
define i8 @u10(i8 %x) { %q = udiv i8 %x, 10
 ret i8 %q }
