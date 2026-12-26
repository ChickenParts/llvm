; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -O2 -verify-machineinstrs < %s | FileCheck %s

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

; An explicit pointer can place the low word at fffe and the high word at 0.
define void @wrapping_ss(ptr addrspace(2) %p, i32 %value) {
; CHECK-LABEL: wrapping_ss:
; CHECK: movw {{%[a-z]+}}, %ss:([[ADDR:%[a-z]+]])
; CHECK: movw {{%[a-z]+}}, %ss:2([[ADDR]])
  store volatile i32 %value, ptr addrspace(2) %p, align 2
  ret void
}
