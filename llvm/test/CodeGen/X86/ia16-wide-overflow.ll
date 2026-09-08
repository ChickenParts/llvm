; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=8086 -verify-machineinstrs -filetype=obj %s -o %t.obj
; RUN: llc -mtriple=ia16-pc-none-elf -mcpu=8086 -verify-machineinstrs %s -o - | FileCheck %s
; i32 is split into legal i16 values on IA-16. Do not send wide overflow
; operations to custom legalization that only handles legal register widths.
declare { i32, i1 } @llvm.usub.with.overflow.i32(i32, i32)
declare { i32, i1 } @llvm.uadd.with.overflow.i32(i32, i32)
define i16 @subtract_overflow(i32 %a, i32 %b, ptr %out) {
; CHECK-LABEL: subtract_overflow:
; CHECK: sbbw
; CHECK: retw
  %pair = call { i32, i1 } @llvm.usub.with.overflow.i32(i32 %a, i32 %b)
  %value = extractvalue { i32, i1 } %pair, 0
  %overflow = extractvalue { i32, i1 } %pair, 1
  store i32 %value, ptr %out, align 2
  %flag = zext i1 %overflow to i16
  ret i16 %flag
}
define i16 @add_overflow(i32 %a, i32 %b, ptr %out) {
; CHECK-LABEL: add_overflow:
; CHECK: adcw
; CHECK: retw
  %pair = call { i32, i1 } @llvm.uadd.with.overflow.i32(i32 %a, i32 %b)
  %value = extractvalue { i32, i1 } %pair, 0
  %overflow = extractvalue { i32, i1 } %pair, 1
  store i32 %value, ptr %out, align 2
  %flag = zext i1 %overflow to i16
  ret i16 %flag
}
