; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s

declare i16 @llvm.ctpop.i16(i16)
declare i32 @llvm.ctpop.i32(i32)
declare i16 @llvm.cttz.i16(i16, i1)
declare i32 @llvm.cttz.i32(i32, i1)

define i16 @ctpop_i16_minsize(i16 %x) minsize {
; CHECK-LABEL: ctpop_i16_minsize:
; CHECK:       callw __popcounthi2
  %count = call i16 @llvm.ctpop.i16(i16 %x)
  ret i16 %count
}

define i32 @ctpop_i32_minsize(i32 %x) minsize {
; CHECK-LABEL: ctpop_i32_minsize:
; CHECK-COUNT-2: callw __popcounthi2
  %count = call i32 @llvm.ctpop.i32(i32 %x)
  ret i32 %count
}

define i16 @cttz_i16_minsize(i16 %x) minsize {
; CHECK-LABEL: cttz_i16_minsize:
; CHECK:       callw __popcounthi2
  %count = call i16 @llvm.cttz.i16(i16 %x, i1 false)
  ret i16 %count
}

define i32 @cttz_i32_minsize(i32 %x) minsize {
; CHECK-LABEL: cttz_i32_minsize:
; CHECK-COUNT-2: callw __popcounthi2
  %count = call i32 @llvm.cttz.i32(i32 %x, i1 false)
  ret i32 %count
}

define i16 @ctpop_i16_speed(i16 %x) {
; CHECK-LABEL: ctpop_i16_speed:
; CHECK-NOT:   callw __popcounthi2
; CHECK-NOT:   callw __popcountsi2
; CHECK:       retw
  %count = call i16 @llvm.ctpop.i16(i16 %x)
  ret i16 %count
}

define i16 @ctpop_i16_optsize(i16 %x) optsize {
; CHECK-LABEL: ctpop_i16_optsize:
; CHECK-NOT:   callw __popcounthi2
; CHECK-NOT:   callw __popcountsi2
; CHECK:       retw
  %count = call i16 @llvm.ctpop.i16(i16 %x)
  ret i16 %count
}
