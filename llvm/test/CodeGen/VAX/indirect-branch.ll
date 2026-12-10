; RUN: llc -mtriple=vax-unknown-none -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-none -filetype=obj < %s | llvm-objdump -d - | FileCheck %s --check-prefix=ENCODING

define i32 @dispatch(ptr %target) {
; CHECK-LABEL: dispatch:
; CHECK:       jmp (%r{{[0-9]+}})
; ENCODING-LABEL: <dispatch>:
; ENCODING:       17 6{{[0-9a-b]}} {{.*}}jmp
  indirectbr ptr %target, [label %first, label %second]
first:
  ret i32 37
second:
  ret i32 19
}
