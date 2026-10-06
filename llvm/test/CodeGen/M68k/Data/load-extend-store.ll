; RUN: llc < %s -mtriple=m68k-linux -mcpu=M68040 -verify-machineinstrs | FileCheck %s

@source = external global i8
@destination = external global i32

define void @sext_i8_load_to_i32_store() {
; CHECK-LABEL: sext_i8_load_to_i32_store:
; CHECK:       lea (source,%pc), [[SRC:%a[0-7]]]
; CHECK:       move.b ([[SRC]]), [[REG:%d[0-7]]]
; CHECK:       ext.w [[REG]]
; CHECK:       ext.l [[REG]]
; CHECK:       lea (destination,%pc), [[DST:%a[0-7]]]
; CHECK:       move.l [[REG]], ([[DST]])
  %byte = load i8, ptr @source, align 1
  %extended = sext i8 %byte to i32
  store i32 %extended, ptr @destination, align 2
  ret void
}

define void @zext_i8_load_to_i32_store() {
; CHECK-LABEL: zext_i8_load_to_i32_store:
; CHECK:       lea (source,%pc), [[SRC:%a[0-7]]]
; CHECK:       moveq #0, [[REG:%d[0-7]]]
; CHECK:       move.b ([[SRC]]), [[REG]]
; CHECK:       lea (destination,%pc), [[DST:%a[0-7]]]
; CHECK:       move.l [[REG]], ([[DST]])
  %byte = load i8, ptr @source, align 1
  %extended = zext i8 %byte to i32
  store i32 %extended, ptr @destination, align 2
  ret void
}
