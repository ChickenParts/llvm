; RUN: llc -mtriple=m68k-unknown-linux-gnu -mcpu=M68000 < %s | FileCheck %s
; RUN: llc -mtriple=m68k-unknown-linux-gnu -mcpu=M68000 -filetype=obj < %s | llvm-objdump -dr - | FileCheck %s --check-prefix=OBJ --implicit-check-not=abort
; OBJ-LABEL: <trap>:
; OBJ-NEXT: {{.*}}4a fc{{.*}}illegal
; OBJ-LABEL: <debugtrap>:
; OBJ-NEXT: {{.*}}4a fc{{.*}}illegal
; OBJ-NOT: abort

declare void @llvm.trap()
declare void @llvm.debugtrap()

define void @trap() {
; CHECK-LABEL: trap:
; CHECK: illegal
  call void @llvm.trap()
  unreachable
}

define void @debugtrap() {
; CHECK-LABEL: debugtrap:
; CHECK: illegal
  call void @llvm.debugtrap()
  ret void
}
