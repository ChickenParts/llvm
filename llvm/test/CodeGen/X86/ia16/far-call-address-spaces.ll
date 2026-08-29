; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -mabi=small -o - %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -mabi=small -filetype=obj -o %t.o %s
; RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=RELOC
;
; A far function symbol is an i32 code pointer in IR, but FARCALL16i has a
; 16-bit offset field plus a GNU segment-base relocation chain. It must be
; retyped before legalization instead of reaching the IA-16 legalizer as an
; illegal i32 TargetGlobalAddress. An indirect 16:16 target must remain a
; four-byte value and use the architectural m16:16 encoding.

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-none-elf"

declare i16 @far_direct(i16) addrspace(6)
declare i16 @near_direct(i16) addrspace(5)
declare cc 128 i16 @legacy_far_direct(i16) addrspace(5)

define i16 @call_far_direct(i16 %value) {
; CHECK-LABEL: call_far_direct:
; CHECK: lcall{{w?}}{{.*}}far_direct
; RELOC: R_386_16 far_direct
; RELOC-NEXT: {{.*}}R_386_SUB16 far_direct!
; RELOC-NEXT: {{.*}}R_386_SEG16 far_direct!
  %result = call addrspace(6) i16 @far_direct(i16 %value)
  ret i16 %result
}

define i16 @call_far_indirect(ptr addrspace(6) %function, i16 %value) {
; CHECK-LABEL: call_far_indirect:
; CHECK: movw
; CHECK: movw
; CHECK: lcall{{w?}} {{.*}}(%bp)
  %result = call addrspace(6) i16 %function(i16 %value)
  ret i16 %result
}

define i16 @call_legacy_far_direct(i16 %value) {
; CHECK-LABEL: call_legacy_far_direct:
; CHECK: lcall{{w?}}{{.*}}legacy_far_direct
; RELOC: R_386_16 legacy_far_direct
; RELOC-NEXT: {{.*}}R_386_SUB16 legacy_far_direct!
; RELOC-NEXT: {{.*}}R_386_SEG16 legacy_far_direct!
  %result = call cc 128 addrspace(5) i16 @legacy_far_direct(i16 %value)
  ret i16 %result
}

; X86_Far16 predates explicit near/far code address spaces. When legacy IR
; applies it to a near pointer, the pointer supplies the offset and the current
; CS supplies the segment before the call is materialized as m16:16.
define i16 @call_legacy_far_indirect(ptr addrspace(5) %function, i16 %value) {
; CHECK-LABEL: call_legacy_far_indirect:
; CHECK: movw %cs
; CHECK: movw
; CHECK: lcall{{w?}} {{.*}}(%bp)
  %result = call cc 128 addrspace(5) i16 %function(i16 %value)
  ret i16 %result
}

define i16 @call_near_direct(i16 %value) {
; CHECK-LABEL: call_near_direct:
; CHECK: callw near_direct
; CHECK-NOT: lcall
  %result = call addrspace(5) i16 @near_direct(i16 %value)
  ret i16 %result
}

define i16 @call_near_indirect(ptr addrspace(5) %function, i16 %value) {
; CHECK-LABEL: call_near_indirect:
; CHECK: callw
; CHECK-NOT: lcall
  %result = call addrspace(5) i16 %function(i16 %value)
  ret i16 %result
}

define i16 @far_definition(i16 %value) addrspace(6) {
; CHECK-LABEL: far_definition:
; CHECK: 6(%bp)
; CHECK: lretw
  ret i16 %value
}
