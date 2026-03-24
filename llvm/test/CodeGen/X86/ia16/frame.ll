; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 < %s | FileCheck %s

; Frame lowering — verify retw is used
define void @with_local() #0 {
; CHECK-LABEL: with_local:
; CHECK: retw
  %x = alloca i16
  store i16 42, ptr %x
  ret void
}

; Function call — callw (direct)
declare void @external()
define void @caller() #0 {
; CHECK-LABEL: caller:
; CHECK: callw external
; CHECK: retw
  call void @external()
  ret void
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
