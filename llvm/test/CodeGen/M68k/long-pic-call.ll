; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68020 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-objdump -d %t | FileCheck %s
; RUN: llvm-readobj -r %t | FileCheck %s --check-prefix=RELOC
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68060 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-objdump -d %t | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -mattr=+isa-68020 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-objdump -d %t | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-readobj -r %t | FileCheck %s --check-prefix=OLD

; CHECK-LABEL: <caller>:
; CHECK: jsr (400{{[0-9]+}},%pc)
; CHECK-LABEL: <near_caller>:
; CHECK: 4e ba {{[0-9a-f ]+}} jsr
; RELOC: R_68K_PLT32 external
; OLD: R_68K_GOTOFF32 callee
; OLD: R_68K_GOTOFF32 callee
; OLD: R_68K_GOTOFF32 external
define void @caller() {
  call void @callee()
  call void asm sideeffect ".space 40000", ""()
  ret void
}

define internal void @callee() noinline {
  ret void
}

define void @near_caller() {
  call void @callee()
  ret void
}

declare void @external()
define void @external_caller() {
  call void @external()
  ret void
}
