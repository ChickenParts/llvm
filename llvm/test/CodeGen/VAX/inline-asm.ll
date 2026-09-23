; RUN: llc -mtriple=vax-none-elf -verify-machineinstrs -O0 -filetype=asm < %s | FileCheck %s

define void @write_pr(i32 %value) {
; CHECK-LABEL: write_pr:
; CHECK: mtpr %r{{[0-9]+}}, $18
  call void asm sideeffect "mtpr $0, $1", "r,i,~{memory}"(i32 %value, i32 18)
  ret void
}

define i32 @read_pr() {
; CHECK-LABEL: read_pr:
; CHECK: mfpr $18, %r{{[0-9]+}}
  %value = call i32 asm sideeffect "mfpr $1, $0", "=r,i"(i32 18)
  ret i32 %value
}
