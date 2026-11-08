; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O1 -verify-machineinstrs < %s | FileCheck %s
; The serialized register words are in least-significant-first order.

define x86_watcallcc i16 @pair_callee(i32 %v) #0 {
; CHECK-LABEL: pair_callee:
; CHECK: movw %cx, %ax
  %hi = lshr i32 %v, 16
  %r = trunc i32 %hi to i16
  ret i16 %r
}

declare x86_watcallcc i16 @pair_external(i32) #0

define i16 @pair_caller() {
; CHECK-LABEL: pair_caller:
; CHECK-DAG: movw $4369, %dx
; CHECK-DAG: movw $8738, %cx
; CHECK: {{l?callw.*pair_external}}
  %r = call x86_watcallcc i16 @pair_external(i32 572657937) #0
  ret i16 %r
}
attributes #0 = { "watcom_parm_regs"="dx,cx" }

define x86_watcallcc i32 @pair_return() #1 {
; CHECK-LABEL: pair_return:
; CHECK-DAG: movw $4369, %dx
; CHECK-DAG: movw $8738, %cx
; CHECK: {{l?retw}}
  ret i32 572657937
}

declare x86_watcallcc i32 @pair_return_external() #1

define i32 @pair_return_caller() {
; CHECK-LABEL: pair_return_caller:
; CHECK: {{l?callw.*pair_return_external}}
; CHECK: movw %dx, %ax
; CHECK: movw %cx, %dx
  %r = call x86_watcallcc i32 @pair_return_external() #1
  ret i32 %r
}
attributes #1 = { "watcom_value_regs"="dx,cx" }

define x86_watcallcc i16 @si_return() #2 {
; CHECK-LABEL: si_return:
; CHECK: movw $17, %si
; CHECK: {{l?retw}}
  ret i16 17
}

declare x86_watcallcc i16 @si_return_external() #2

define i16 @si_return_caller() {
; CHECK-LABEL: si_return_caller:
; CHECK: {{l?callw.*si_return_external}}
; CHECK: movw %si, %ax
  %r = call x86_watcallcc i16 @si_return_external() #2
  ret i16 %r
}
attributes #2 = { "watcom_value_regs"="si" }

define x86_watcallcc i16 @bx_return() #3 {
; CHECK-LABEL: bx_return:
; CHECK: movw $17, %bx
; CHECK: {{l?retw}}
  ret i16 17
}
declare x86_watcallcc i16 @bx_return_external() #3
define i16 @bx_return_caller() {
; CHECK-LABEL: bx_return_caller:
; CHECK: {{l?callw.*bx_return_external}}
; CHECK: movw %bx, %ax
  %r = call x86_watcallcc i16 @bx_return_external() #3
  ret i16 %r
}
attributes #3 = { "watcom_value_regs"="bx" }

define x86_watcallcc i16 @cx_return() #4 {
; CHECK-LABEL: cx_return:
; CHECK: movw $17, %cx
; CHECK: {{l?retw}}
  ret i16 17
}
declare x86_watcallcc i16 @cx_return_external() #4
define i16 @cx_return_caller() {
; CHECK-LABEL: cx_return_caller:
; CHECK: {{l?callw.*cx_return_external}}
; CHECK: movw %cx, %ax
  %r = call x86_watcallcc i16 @cx_return_external() #4
  ret i16 %r
}
attributes #4 = { "watcom_value_regs"="cx" }

define x86_watcallcc i16 @di_return() #5 {
; CHECK-LABEL: di_return:
; CHECK: movw $17, %di
; CHECK: {{l?retw}}
  ret i16 17
}
declare x86_watcallcc i16 @di_return_external() #5
define i16 @di_return_caller() {
; CHECK-LABEL: di_return_caller:
; CHECK: {{l?callw.*di_return_external}}
; CHECK: movw %di, %ax
  %r = call x86_watcallcc i16 @di_return_external() #5
  ret i16 %r
}
attributes #5 = { "watcom_value_regs"="di" }
