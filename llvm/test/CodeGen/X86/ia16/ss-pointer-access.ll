; RUN: llc -mtriple=ia16 -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,O0
; RUN: llc -mtriple=ia16 -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s

; AS2 pointers retain SS semantics after being passed to a helper in a GPR.
define i16 @ss_load(ptr addrspace(2) %p) {
; CHECK-LABEL: ss_load:
; CHECK: movw %ss:({{%[bs]i|%bx|%di}}), %ax
  %v = load i16, ptr addrspace(2) %p
  ret i16 %v
}

define void @ss_store_offset(ptr addrspace(2) %p, i16 %v) {
; CHECK-LABEL: ss_store_offset:
; CHECK: movw {{%[a-z]+}}, %ss:6(
  %q = getelementptr i16, ptr addrspace(2) %p, i16 3
  store i16 %v, ptr addrspace(2) %q
  ret void
}

define i16 @ss_indexed(ptr addrspace(2) %p, i16 %i) {
; CHECK-LABEL: ss_indexed:
; CHECK: movw %ss:{{.*}}, %ax
  %q = getelementptr i16, ptr addrspace(2) %p, i16 %i
  %v = load i16, ptr addrspace(2) %q
  ret i16 %v
}

define i16 @ss_zext(ptr addrspace(2) %p) {
; CHECK-LABEL: ss_zext:
; CHECK: movb %ss:({{.*}}), %al
  %v = load i8, ptr addrspace(2) %p
  %w = zext i8 %v to i16
  ret i16 %w
}

define i16 @ss_sext(ptr addrspace(2) %p) {
; CHECK-LABEL: ss_sext:
; CHECK: movb %ss:({{.*}}), %al
  %v = load i8, ptr addrspace(2) %p
  %w = sext i8 %v to i16
  ret i16 %w
}

; Ordinary near pointers continue to use the data segment.
define i16 @ds_load(ptr %p) {
; CHECK-LABEL: ds_load:
; CHECK-NOT: %ss:
; CHECK: movw ({{%[a-z]+}}), %ax
  %v = load i16, ptr %p
  ret i16 %v
}

; Pin the address to SI to cover an alternate 8086 DS-default address register.
define i16 @ss_si_offset(ptr addrspace(2) %p) {
; CHECK-LABEL: ss_si_offset:
; CHECK: movw %ss:4(%si), %ax
  %si = call ptr addrspace(2) asm "", "={si},0"(ptr addrspace(2) %p)
  %q = getelementptr i16, ptr addrspace(2) %si, i16 2
  %v = load i16, ptr addrspace(2) %q
  ret i16 %v
}

; Materialized outgoing argument addresses denote SS, not DS.
declare void @take_word(i16)
define void @stack_arg(i16 %x) {
; CHECK-LABEL: stack_arg:
; O0: movw {{.*}}, %ss:
; CHECK: callw take_word
  call void @take_word(i16 %x)
  ret void
}

; Generic pointer casts of an automatic object still refer to stack storage.
define i16 @local_across_blocks(i1 %condition) {
; CHECK-LABEL: local_across_blocks:
; O0: movw %ss:
  %local = alloca [4 x i16], align 2, addrspace(2)
  %generic = addrspacecast ptr addrspace(2) %local to ptr
  store volatile i16 7, ptr %generic
  br i1 %condition, label %read, label %other
read:
  %v = load volatile i16, ptr %generic
  ret i16 %v
other:
  ret i16 0
}
