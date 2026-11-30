; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 < %s | FileCheck %s --check-prefix=FAR
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -filetype=obj < %s -o %t.o
; RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=FAR-RELOC
; RUN: sed 's/ia16-far-runtime/ia16-disabled-runtime/g' %s | llc -mtriple=ia16-none-elf -mcpu=8086 -O0 | FileCheck %s --check-prefix=NEAR

; Compiler-generated runtime calls use the module's opt-in ABI. Explicit C
; calls keep their declared near ABI.

define i32 @divide_signed(i32 %lhs, i32 %rhs) {
; FAR-LABEL: divide_signed:
; FAR: lcallw $"__divsi3!"@SEG16, $__divsi3
; NEAR-LABEL: divide_signed:
; NEAR: callw __divsi3
  %result = sdiv i32 %lhs, %rhs
  ret i32 %result
}

define i32 @remainder_unsigned(i32 %lhs, i32 %rhs) {
; FAR-LABEL: remainder_unsigned:
; FAR: lcallw $"__umodsi3!"@SEG16, $__umodsi3
; NEAR-LABEL: remainder_unsigned:
; NEAR: callw __umodsi3
  %result = urem i32 %lhs, %rhs
  ret i32 %result
}

declare ptr @memcpy(ptr, ptr, i16)

define ptr @copy_near_libc(ptr %dst, ptr %src, i16 %size) {
; FAR-LABEL: copy_near_libc:
; FAR: callw memcpy
  %result = call ptr @memcpy(ptr %dst, ptr %src, i16 %size)
  ret ptr %result
}

declare float @llvm.sqrt.f32(float)

define float @sqrt_near_libm(float %value) {
; FAR-LABEL: sqrt_near_libm:
; FAR: callw sqrtf
  %result = call float @llvm.sqrt.f32(float %value)
  ret float %result
}

!llvm.module.flags = !{!0, !1}
!0 = !{i32 1, !"target-abi", !"small"}
!1 = !{i32 1, !"ia16-far-runtime", i32 1}

; FAR-RELOC: R_386_16 __divsi3
; FAR-RELOC-NEXT: {{.*}} R_386_SUB16 __divsi3!
; FAR-RELOC-NEXT: {{.*}} R_386_SEG16 __divsi3!
