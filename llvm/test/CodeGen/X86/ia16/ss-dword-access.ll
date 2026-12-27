; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=I386
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=I8086

; Compiler-owned frame objects are contained in the active stack segment,
; even when the ABI aligns them only to a word.
declare void @escape(ptr addrspace(2))

define i32 @local_ss(i32 %value) {
; CHECK-LABEL: local_ss:
; CHECK: movl %e{{[a-z]+}}, -{{[0-9]+}}(%bp)
; CHECK: callw escape
; CHECK: movl -{{[0-9]+}}(%bp), %e{{[a-z]+}}
  %local = alloca i32, align 2, addrspace(2)
  %adjusted = add i32 %value, 7
  store volatile i32 %adjusted, ptr addrspace(2) %local, align 2
  call void @escape(ptr addrspace(2) %local)
  %result = load volatile i32, ptr addrspace(2) %local, align 2
  ret i32 %result
}

; A bounded offset can use a native load and store even with word alignment.
define void @bounded_ss(i16 %src, i16 %dst) {
; CHECK-LABEL: bounded_ss:
; CHECK: movl %ss:({{%[a-z]+}}), [[VAL:%e[a-z]+]]
; CHECK: movl [[VAL]], %ss:({{%[a-z]+}})
  %s = and i16 %src, 32766
  %d = and i16 %dst, 32766
  %sp = inttoptr i16 %s to ptr addrspace(2)
  %dp = inttoptr i16 %d to ptr addrspace(2)
  %val = load i32, ptr addrspace(2) %sp, align 2
  store i32 %val, ptr addrspace(2) %dp, align 2
  ret void
}

; Clang marks ordinary typed C object accesses with the original access width.
; This local proof lets an align-2 object access use one native dword even
; though an unannotated IR pointer could be fffe and wrap in the stack segment.
define i32 @object_ss_load(ptr addrspace(2) %p) {
; I386-LABEL: object_ss_load:
; I386: movl %ss:
; I386-NOT: movzwl %ss:
; I8086-LABEL: object_ss_load:
; I8086-NOT: movl %ss:
; I8086-COUNT-2: movw %ss:
  %v = load i32, ptr addrspace(2) %p, align 2, !ia16.nonwrapping-object !0
  ret i32 %v
}

define void @object_ss_store(ptr addrspace(2) %p, i32 %v) {
; I386-LABEL: object_ss_store:
; I386: movl {{.*}}, %ss:
; I386-NOT: movw {{.*}}, %ss:
; I8086-LABEL: object_ss_store:
; I8086-NOT: movl {{.*}}, %ss:
; I8086-COUNT-2: movw {{.*}}, %ss:
  store i32 %v, ptr addrspace(2) %p, align 2, !ia16.nonwrapping-object !0
  ret void
}

define i64 @object_ss_i64_load(ptr addrspace(2) %p) {
; I386-LABEL: object_ss_i64_load:
; I386-COUNT-2: movl %ss:
; I8086-LABEL: object_ss_i64_load:
; I8086-NOT: movl %ss:
; I8086-COUNT-4: movw %ss:
  %v = load i64, ptr addrspace(2) %p, align 2, !ia16.nonwrapping-object !1
  ret i64 %v
}

; The metadata records the original width. It cannot authorize a widened load
; after an optimizer has changed an i32 access to i64.
define i64 @object_width_mismatch(ptr addrspace(2) %p) {
; I386-LABEL: object_width_mismatch:
; I386-NOT: movl %ss:
; I386-COUNT-2: movw %ss:
; I386-COUNT-2: movzwl %ss:
  %v = load i64, ptr addrspace(2) %p, align 2, !ia16.nonwrapping-object !0
  ret i64 %v
}

; An explicit pointer can place the low word at fffe and the high word at 0.
define void @wrapping_ss(ptr addrspace(2) %p, i32 %value) {
; CHECK-LABEL: wrapping_ss:
; CHECK: movw {{%[a-z]+}}, %ss:([[ADDR:%[a-z]+]])
; CHECK: movw {{%[a-z]+}}, %ss:2([[ADDR]])
  store volatile i32 %value, ptr addrspace(2) %p, align 2
  ret void
}

!0 = !{i32 4}
!1 = !{i32 8}
