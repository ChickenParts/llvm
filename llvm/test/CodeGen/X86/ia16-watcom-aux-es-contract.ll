; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O1 -verify-machineinstrs < %s | FileCheck %s
target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i16:16:16-i32:16:32-A2-n8:16-S16"

define x86_watcallcc i16 @es_callee(i32 %v) #0 {
; CHECK-LABEL: es_callee:
; CHECK: movw %es, %ax
  %hi = lshr i32 %v, 16
  %r = trunc i32 %hi to i16
  ret i16 %r
}

declare x86_watcallcc i16 @es_external(i32) #0

define i16 @es_caller() {
; CHECK-LABEL: es_caller:
; CHECK-DAG: movw $4369, %di
; CHECK-DAG: movw $8738, %ax
; CHECK: movw %ax, %es
; CHECK: {{l?callw.*es_external}}
  %r = call x86_watcallcc i16 @es_external(i32 572657937) #0
  ret i16 %r
}
attributes #0 = { "watcom_parm_regs"="di,es" }

define x86_watcallcc i32 @es_return() #1 {
; CHECK-LABEL: es_return:
; CHECK-DAG: movw $4369, %bx
; CHECK-DAG: movw $8738, %ax
; CHECK: movw %ax, %es
; CHECK: {{l?retw}}
  ret i32 572657937
}

declare x86_watcallcc i32 @es_return_external() #1

define i32 @es_return_caller() {
; CHECK-LABEL: es_return_caller:
; CHECK: {{l?callw.*es_return_external}}
; CHECK: movw %bx, %ax
; CHECK: movw %es, %dx
  %r = call x86_watcallcc i32 @es_return_external() #1
  ret i32 %r
}
attributes #1 = { "watcom_value_regs"="bx,es" }

define x86_watcallcc i16 @es_pair_read(ptr addrspace(3) %p, ptr addrspace(3) %q) #2 {
; CHECK-LABEL: es_pair_read:
; CHECK: movw %es, %ax
; CHECK: movw %dx, %es
; CHECK: movw %es:(%bx), %dx
; CHECK: movw %ax, %es
; CHECK: movw %es:(%di), %ax
  %a = load volatile i16, ptr addrspace(3) %q
  %b = load volatile i16, ptr addrspace(3) %p
  %r = add i16 %a, %b
  ret i16 %r
}
attributes #2 = { "watcom_parm_regs"="di,es,bx,dx" }

declare x86_watcallcc ptr addrspace(3) @es_ptr_external() #1

define i16 @es_load_returned_ptr() {
; CHECK-LABEL: es_load_returned_ptr:
; CHECK: {{l?callw.*es_ptr_external}}
; CHECK: movw %es, %ax
; CHECK: movw %ax, %es
; CHECK: movw %es:(%bx), %ax
  %p = call x86_watcallcc ptr addrspace(3) @es_ptr_external() #1
  %v = load volatile i16, ptr addrspace(3) %p
  ret i16 %v
}

define i16 @es_outgoing_far_load(ptr addrspace(3) %p) {
; CHECK-LABEL: es_outgoing_far_load:
; CHECK: movw %es:(%bx), %di
; CHECK: movw %es:2(%bx), %ax
; CHECK: movw %ax, %es
; CHECK: {{l?callw.*es_external}}
  %v = load volatile i32, ptr addrspace(3) %p
  %r = call x86_watcallcc i16 @es_external(i32 %v) #0
  ret i16 %r
}
