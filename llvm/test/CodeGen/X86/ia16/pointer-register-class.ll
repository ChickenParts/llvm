; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 < %s | grep -v '\.cfi_' | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 < %s | grep -v '\.cfi_' | FileCheck %s

; A near pointer is a 16-bit value on IA-16. No generic register hook may
; inflate it to GR32 or emit an address-size override.

; CHECK-NOT: %eax
; CHECK-NOT: %ebx
; CHECK-NOT: %ecx
; CHECK-NOT: %edx
; CHECK-NOT: %esi
; CHECK-NOT: %edi
; CHECK-NOT: %ebp
; CHECK-NOT: %esp
; CHECK-NOT: addr32

; CHECK-LABEL: load_next:
; CHECK: movw
; CHECK: retw

define i16 @load_next(ptr %p) {
entry:
  %next = getelementptr i16, ptr %p, i16 1
  %value = load i16, ptr %next, align 2
  ret i16 %value
}

; CHECK-LABEL: select_i16:
; CHECK-NOT: cmpl
; CHECK-NOT: testl
; CHECK: retw

define i16 @select_i16(i16 %x) {
entry:
  switch i16 %x, label %default [
    i16 1, label %one
    i16 2, label %two
    i16 3, label %three
  ]
one:
  ret i16 11
two:
  ret i16 22
three:
  ret i16 33
default:
  ret i16 44
}
