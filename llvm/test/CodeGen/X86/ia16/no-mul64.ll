; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 < %s | grep -v '\.cfi_' | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O1 < %s | grep -v '\.cfi_' | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 < %s | grep -v '\.cfi_' | FileCheck %s

; Broad negative regression: no 8086 target output may reference GR64,
; GR32, or emit MUL64/MUL32/IMUL64/IMUL32. The only legal wide multiply
; on IA-16 is MUL r/m16 (mulw), producing DX:AX. This test guards
; against future regressions that might re-introduce 64-bit-mode codegen
; into 16-bit output.
;
; DWARF CFI directives use the GR32 DWARF register names (%ebp, %edi, ...)
; as aliases for 16-bit callee-saved registers. Strip `.cfi_*` lines before
; FileCheck so those aliases don't trip the GR32-name CHECK-NOTs.

; CHECK-NOT: mulq
; CHECK-NOT: mull
; CHECK-NOT: imulq
; CHECK-NOT: imull
; CHECK-NOT: %rax
; CHECK-NOT: %rbx
; CHECK-NOT: %rcx
; CHECK-NOT: %rdx
; CHECK-NOT: %rsi
; CHECK-NOT: %rdi
; CHECK-NOT: %rbp
; CHECK-NOT: %rsp
; CHECK-NOT: %eax
; CHECK-NOT: %ebx
; CHECK-NOT: %ecx
; CHECK-NOT: %edx
; CHECK-NOT: %esi
; CHECK-NOT: %edi
; CHECK-NOT: %ebp
; CHECK-NOT: %esp

define i32 @u32_times_u32(i32 %a, i32 %b) {
  %r = mul i32 %a, %b
  ret i32 %r
}

define i32 @u32_times_const(i32 %a) {
  %r = mul i32 %a, 42
  ret i32 %r
}

define i16 @u16_mulhi(i16 %a, i16 %b) {
  %ax = zext i16 %a to i32
  %bx = zext i16 %b to i32
  %m  = mul i32 %ax, %bx
  %hi = lshr i32 %m, 16
  %h16 = trunc i32 %hi to i16
  ret i16 %h16
}

define i32 @u32_loop(i32 %n) {
entry:
  br label %loop
loop:
  %i = phi i32 [ %n, %entry ], [ %i2, %loop ]
  %s = phi i32 [ 0, %entry ], [ %s2, %loop ]
  %s2 = add i32 %s, %i
  %i2 = sub i32 %i, 1
  %cond = icmp ugt i32 %i2, 0
  br i1 %cond, label %loop, label %done
done:
  ret i32 %s2
}
