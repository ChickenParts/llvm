; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s
;
; Large structure accesses through far pointers must use explicit segment:offset
; lowering.  The DataLayout is kept in sync with Clang and TargetParser: far and
; huge pointers are 32-bit values with 16-bit ABI alignment, and stack objects
; live in the explicit near alloca address space (AS2).

target datalayout = "e-m:e-A2-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"

%Huge = type { [40000 x i8], i16, [30000 x i8], i16 }

; CHECK-LABEL: load_first_word:
; CHECK: movw
; CHECK: retw

define i16 @load_first_word(ptr addrspace(3) %p) {
entry:
  %field = getelementptr %Huge, ptr addrspace(3) %p, i16 0, i32 1
  %value = load i16, ptr addrspace(3) %field, align 2
  ret i16 %value
}

; CHECK-LABEL: store_second_word:
; CHECK: movw
; CHECK: retw

define void @store_second_word(ptr addrspace(3) %p, i16 %value) {
entry:
  %field = getelementptr %Huge, ptr addrspace(3) %p, i16 0, i32 3
  store i16 %value, ptr addrspace(3) %field, align 2
  ret void
}

; Variable indexing forces the generic type legalizer to split an i32 offset
; into i16 pieces.  The IA-16 selector has an explicit i16 SMUL_LOHI path using
; 8086 MUL/IMUL and must not fall into a 32-bit multiply pattern.
; CHECK-LABEL: load_indexed:
; CHECK-NOT: %eax
; CHECK-NOT: %edx
; CHECK: imulw
; CHECK: retw

define i16 @load_indexed(ptr addrspace(3) %p, i16 %index) {
entry:
  %element = getelementptr %Huge, ptr addrspace(3) %p, i16 %index
  %field = getelementptr %Huge, ptr addrspace(3) %element, i16 0, i32 1
  %value = load i16, ptr addrspace(3) %field, align 2
  ret i16 %value
}

; Negative indexing checks signed high-half construction and the far-address
; carry path.
; CHECK-LABEL: load_previous:
; CHECK-NOT: %eax
; CHECK-NOT: %edx
; CHECK: imulw
; CHECK: retw

define i16 @load_previous(ptr addrspace(3) %p, i16 %index) {
entry:
  %negative = sub i16 0, %index
  %element = getelementptr %Huge, ptr addrspace(3) %p, i16 %negative
  %field = getelementptr %Huge, ptr addrspace(3) %element, i16 0, i32 3
  %value = load i16, ptr addrspace(3) %field, align 2
  ret i16 %value
}
