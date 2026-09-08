; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s -o /dev/null
;
; Compact/large default data pointers are far, but stack frame indices are
; always 16-bit SS-relative near pointers in AS2.

target datalayout = "e-m:e-p:32:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-none-elf"

define i16 @stack_object(i16 %x) {
entry:
  %local = alloca i16, align 2, addrspace(2)
  store volatile i16 %x, ptr addrspace(2) %local, align 2
  %v = load volatile i16, ptr addrspace(2) %local, align 2
  %r = add i16 %v, 1
  ret i16 %r
}

; A nontrivial object keeps multiple frame-index users alive and catches any
; late recreation of the address as the far AS0 pointer type.
define i16 @stack_array(i16 %index, i16 %value) {
entry:
  %array = alloca [32 x i16], align 2, addrspace(2)
  %slot = getelementptr [32 x i16], ptr addrspace(2) %array, i16 0, i16 %index
  store volatile i16 %value, ptr addrspace(2) %slot, align 2
  %first = getelementptr [32 x i16], ptr addrspace(2) %array, i16 0, i16 0
  %v = load volatile i16, ptr addrspace(2) %first, align 2
  ret i16 %v
}
