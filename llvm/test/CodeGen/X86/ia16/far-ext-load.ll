; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -filetype=obj < %s -o %t.o
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -filetype=obj < %s -o %t.obj

; Extending loads must not read neighboring bytes or words.

define i32 @zext8(ptr addrspace(3) %p) {
; CHECK-LABEL: zext8:
; CHECK: movb %es:
; CHECK-NOT: %es:
; CHECK: retw
  %v = load i8, ptr addrspace(3) %p, align 1
  %r = zext i8 %v to i32
  ret i32 %r
}

define i32 @sext8(ptr addrspace(3) %p) {
; CHECK-LABEL: sext8:
; CHECK: movb %es:
; CHECK-NOT: %es:
; CHECK: retw
  %v = load i8, ptr addrspace(3) %p, align 1
  %r = sext i8 %v to i32
  ret i32 %r
}

define i32 @zext16(ptr addrspace(3) %p) {
; CHECK-LABEL: zext16:
; CHECK: movw %es:
; CHECK-NOT: %es:
; CHECK: retw
  %v = load i16, ptr addrspace(3) %p, align 1
  %r = zext i16 %v to i32
  ret i32 %r
}

define i32 @sext16(ptr addrspace(3) %p) {
; CHECK-LABEL: sext16:
; CHECK: movw %es:
; CHECK-NOT: %es:
; CHECK: retw
  %v = load i16, ptr addrspace(3) %p, align 1
  %r = sext i16 %v to i32
  ret i32 %r
}

define i32 @load32(ptr addrspace(3) %p) {
; CHECK-LABEL: load32:
; CHECK: movw %es:
; CHECK: movw %es:
; CHECK: retw
  %v = load i32, ptr addrspace(3) %p, align 1
  ret i32 %v
}

define i32 @zext16_as4(ptr addrspace(4) %p) {
; CHECK-LABEL: zext16_as4:
; CHECK: movw %es:
; CHECK-NOT: %es:
; CHECK: retw
  %v = load i16, ptr addrspace(4) %p, align 1
  %r = zext i16 %v to i32
  ret i32 %r
}

define i32 @zext16_as6(ptr addrspace(6) %p) {
; CHECK-LABEL: zext16_as6:
; CHECK: movw %es:
; CHECK-NOT: %es:
; CHECK: retw
  %v = load i16, ptr addrspace(6) %p, align 1
  %r = zext i16 %v to i32
  ret i32 %r
}

define i16 @zext8_to16(ptr addrspace(3) %p) {
; CHECK-LABEL: zext8_to16:
; CHECK: movb %es:
; CHECK-NOT: %es:
; CHECK: retw
  %v = load i8, ptr addrspace(3) %p, align 1
  %r = zext i8 %v to i16
  ret i16 %r
}
