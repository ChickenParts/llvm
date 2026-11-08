; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O1 -verify-machineinstrs < %s | FileCheck %s
;
; The contract lists one 16-bit register per argument. Both definition and
; call must use those registers, including callee-saved SI and DI.

define x86_watcallcc i16 @callee(i16 %a, i16 %b, i16 %c) #0 {
; CHECK-LABEL: callee:
; CHECK: movw %di, %ax
; CHECK: addw %cx, %ax
; CHECK: addw %dx, %ax
  %ab = add i16 %a, %b
  %r = add i16 %ab, %c
  ret i16 %r
}

declare x86_watcallcc i16 @external(i16, i16, i16) #0

define i16 @caller() {
; CHECK-LABEL: caller:
; CHECK: movw $11, %di
; CHECK: movw $22, %cx
; CHECK: movw $33, %dx
; CHECK: {{l?callw.*external}}
  %r = call x86_watcallcc i16 @external(i16 11, i16 22, i16 33) #0
  ret i16 %r
}

attributes #0 = { "watcom_parm_regs"="di,cx,dx" }
