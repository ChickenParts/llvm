; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs -asm-verbose=false < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs -filetype=obj %s -o %t.o

define i32 @load_signed8(ptr %p) {
; CHECK-LABEL: load_signed8:
; CHECK: cvtbl 0(%r{{[0-9]+}}), %r{{[0-9]+}}
  %v = load volatile i8, ptr %p
  %r = sext i8 %v to i32
  ret i32 %r
}
define i32 @load_unsigned8(ptr %p) {
; CHECK-LABEL: load_unsigned8:
; CHECK: movzbl 0(%r{{[0-9]+}}), %r{{[0-9]+}}
  %v = load volatile i8, ptr %p
  %r = zext i8 %v to i32
  ret i32 %r
}
define i32 @load_signed16(ptr %p) {
; CHECK-LABEL: load_signed16:
; CHECK: cvtwl 0(%r{{[0-9]+}}), %r{{[0-9]+}}
  %v = load volatile i16, ptr %p
  %r = sext i16 %v to i32
  ret i32 %r
}
define i32 @load_unsigned16(ptr %p) {
; CHECK-LABEL: load_unsigned16:
; CHECK: movzwl 0(%r{{[0-9]+}}), %r{{[0-9]+}}
  %v = load volatile i16, ptr %p
  %r = zext i16 %v to i32
  ret i32 %r
}
define void @store8(ptr %p, i32 %value) {
; CHECK-LABEL: store8:
; CHECK: movb %r{{[0-9]+}}, 0(%r{{[0-9]+}})
  %v = trunc i32 %value to i8
  store volatile i8 %v, ptr %p
  ret void
}
define void @store16(ptr %p, i32 %value) {
; CHECK-LABEL: store16:
; CHECK: movw %r{{[0-9]+}}, 0(%r{{[0-9]+}})
  %v = trunc i32 %value to i16
  store volatile i16 %v, ptr %p
  ret void
}
