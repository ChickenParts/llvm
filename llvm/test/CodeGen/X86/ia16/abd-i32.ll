; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs -o %t.s %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs -o %t.s %s

; IA16 has no legal i32 register type.  These min/max forms are combined
; into ISD::ABDS/ABDU before integer type legalization.  They must be
; expanded into legal i16 parts instead of reaching X86 ReplaceNodeResults.
declare i32 @llvm.smax.i32(i32, i32)
declare i32 @llvm.smin.i32(i32, i32)
declare i32 @llvm.umax.i32(i32, i32)
declare i32 @llvm.umin.i32(i32, i32)

define i32 @signed_abs_difference(i32 %x, i32 %y) {
entry:
  %max = call i32 @llvm.smax.i32(i32 %x, i32 %y)
  %min = call i32 @llvm.smin.i32(i32 %x, i32 %y)
  %diff = sub i32 %max, %min
  ret i32 %diff
}

define i32 @unsigned_abs_difference(i32 %x, i32 %y) {
entry:
  %max = call i32 @llvm.umax.i32(i32 %x, i32 %y)
  %min = call i32 @llvm.umin.i32(i32 %x, i32 %y)
  %diff = sub i32 %max, %min
  ret i32 %diff
}
