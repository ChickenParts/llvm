; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O1 -verify-machineinstrs < %s | FileCheck %s
define x86_watcallcc void @definition() #0 {
; CHECK-LABEL: definition:
; CHECK: movw %ds, {{.*}}(%bp)
; CHECK: movw {{%[a-z]+}}, %ds
; CHECK: movw {{.*}}(%bp), %ds
; CHECK: retw
  call void asm sideeffect "movw $0, %ds", "r,~{ds}"(i16 24576)
  ret void
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="ds" }
