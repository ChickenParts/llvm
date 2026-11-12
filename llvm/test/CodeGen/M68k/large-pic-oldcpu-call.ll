; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-readobj -r %t | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68010 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-readobj -r %t | FileCheck %s
; CHECK-NOT: R_68K_PLT16
; CHECK-DAG: R_68K_GOTOFF32 external
; CHECK-DAG: R_68K_GOTOFF32 local
; CHECK-DAG: R_68K_GOTOFF32 __adddf3
; CHECK-NOT: R_68K_PLT16

declare void @external()
define internal void @local() noinline { ret void }
define void @call_both() {
  call void @external()
  call void @local()
  ret void
}
define double @libcall(double %x, double %y) {
  %r = fadd double %x, %y
  ret double %r
}
