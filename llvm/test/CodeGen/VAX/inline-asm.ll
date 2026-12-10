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

@scb = external global i8, align 1

define void @write_scbb() {
; CHECK-LABEL: write_scbb:
; CHECK: mtpr $scb-2147483648, $17
  call void asm sideeffect "mtpr $0, $$0x11", "imr,~{memory}"(i32 ptrtoint (ptr getelementptr (i8, ptr @scb, i32 -2147483648) to i32))
  ret void
}
