; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s

; Test LES optimization: loading a far pointer from memory and dereferencing it
; should use LES instead of two separate MOV16rm + MOV16sr instructions.

declare i16 @llvm.x86.far.load.i16(i16, i16)
declare i8 @llvm.x86.far.load.i8(i16, i16)
declare void @llvm.x86.far.store.i16(i16, i16, i16)
declare void @llvm.x86.far.store.i8(i16, i16, i8)

; Load a far pointer (i32 = seg:off) from a flat memory location,
; then dereference it using a far load.
define i16 @les_far_load_i16(ptr %fptr_addr) #0 {
; CHECK-LABEL: les_far_load_i16:
; CHECK: lesw {{.*}}, %[[REG:[a-z]+]]
; CHECK-NEXT: movw %es:(%[[REG]]), %ax
; CHECK: retw
  %fptr = load i32, ptr %fptr_addr
  %off = trunc i32 %fptr to i16
  %seg32 = lshr i32 %fptr, 16
  %seg = trunc i32 %seg32 to i16
  %val = call i16 @llvm.x86.far.load.i16(i16 %seg, i16 %off)
  ret i16 %val
}

; Same pattern but with an i8 far load.
define i8 @les_far_load_i8(ptr %fptr_addr) #0 {
; CHECK-LABEL: les_far_load_i8:
; CHECK: lesw {{.*}}, %[[REG:[a-z]+]]
; CHECK-NEXT: movb %es:(%[[REG]]), %al
; CHECK: retw
  %fptr = load i32, ptr %fptr_addr
  %off = trunc i32 %fptr to i16
  %seg32 = lshr i32 %fptr, 16
  %seg = trunc i32 %seg32 to i16
  %val = call i8 @llvm.x86.far.load.i8(i16 %seg, i16 %off)
  ret i8 %val
}

; Load a far pointer from memory and do a far store through it.
define void @les_far_store_i16(ptr %fptr_addr, i16 %val) #0 {
; CHECK-LABEL: les_far_store_i16:
; CHECK: lesw {{.*}}, %[[REG:[a-z]+]]
; CHECK-NEXT: movw %{{[a-z]+}}, %es:(%[[REG]])
; CHECK: retw
  %fptr = load i32, ptr %fptr_addr
  %off = trunc i32 %fptr to i16
  %seg32 = lshr i32 %fptr, 16
  %seg = trunc i32 %seg32 to i16
  call void @llvm.x86.far.store.i16(i16 %seg, i16 %off, i16 %val)
  ret void
}

; Test that the default expansion still works when seg/off don't come from
; adjacent memory loads (no LES optimization).
define i16 @no_les_separate_regs(i16 %seg, i16 %off) #0 {
; CHECK-LABEL: no_les_separate_regs:
; CHECK: movw %{{[a-z]+}}, %es
; CHECK: movw %es:(%{{[a-z]+}}), %ax
; CHECK: retw
  %val = call i16 @llvm.x86.far.load.i16(i16 %seg, i16 %off)
  ret i16 %val
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
